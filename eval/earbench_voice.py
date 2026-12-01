"""EarBench-Voice (English): spoken assistant commands -> function calls, scored end to end.

Audio: SLURP test split, close-talk "-headset" recordings (Bastianelli et al., EMNLP 2020).
  Labels CC BY 4.0 (github.com/pswietojanski/slurp); audio CC BY-NC 4.0 (zenodo.org/record/4274930).
  We redistribute neither: this script downloads both from their sources.
Task: 22 SLURP intents that an earbuds assistant actually performs become 22 tools; each
  intent's entity types become that tool's (string) arguments. The model hears nothing:
  speech goes through an ASR model first (cascade), exactly as on the phone.
Metrics, per model, on ASR text and on the gold transcript:
  function  = right tool chosen
  command   = right tool AND every gold slot filled under the right name, value matching the
              spoken span (token F1 >= 0.5 after lowercasing, so "ten am" vs "10 am" is a miss
              only if most words differ). Extra arguments are not penalised.
  modal deploy earbench_voice.py; then fetch.remote() once, bench.remote([...model dirs])
"""
import json
import pathlib
import re

import modal

HERE = pathlib.Path(__file__).parent
image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("git", "ffmpeg")
    .pip_install("torch==2.5.1", "transformers==4.57.1", "accelerate>=1.0", "huggingface_hub<1.0",
                 "soundfile", "librosa")
    .add_local_file(HERE / "mobile_actions_eval.py", "/app/mobile_actions_eval.py")
)
vol = modal.Volume.from_name("edith-v5", create_if_missing=True)
app = modal.App("edith-earbench", image=image)
ROOT = "/runs/earbench"

INTENTS = {
    "alarm_set": "Sets an alarm.",
    "alarm_query": "Lists the alarms that are set.",
    "alarm_remove": "Removes an alarm.",
    "calendar_set": "Creates a calendar event or reminder.",
    "calendar_query": "Looks up calendar events.",
    "calendar_remove": "Deletes calendar events.",
    "email_sendemail": "Sends an email.",
    "email_query": "Checks the inbox for emails.",
    "email_querycontact": "Looks up a contact's details.",
    "play_music": "Plays music.",
    "play_radio": "Plays a radio station.",
    "play_podcasts": "Plays a podcast.",
    "play_audiobook": "Plays an audiobook.",
    "weather_query": "Gets the weather forecast.",
    "datetime_query": "Tells the date or time.",
    "news_query": "Gets the news.",
    "audio_volume_up": "Turns the volume up.",
    "audio_volume_down": "Turns the volume down.",
    "audio_volume_mute": "Mutes the sound.",
    "lists_createoradd": "Creates a list or adds an item to a list.",
    "lists_query": "Reads out a list.",
    "lists_remove": "Removes an item from a list or deletes a list.",
}
SLOT = re.compile(r"\[(\w+) : ([^\]]+)\]")


def slots(annotation):
    out = {}
    for k, v in SLOT.findall(annotation):
        out.setdefault(k, v.strip())
    return out


def load():
    import subprocess
    if not pathlib.Path("/tmp/slurp").exists():
        subprocess.run(["git", "clone", "--depth", "1", "https://github.com/pswietojanski/slurp", "/tmp/slurp"], check=True)
    rows = {}
    for split in ("train", "devel", "test"):
        p = pathlib.Path(f"/tmp/slurp/dataset/slurp/{split}.jsonl")
        rows[split] = [json.loads(l) for l in open(p)] if p.exists() else []
    return rows


def tool_args(rows, share=0.05, cap=4):
    """Per intent, the entity types that appear in at least 5% of its train+devel examples
    (at most 4): what a user actually says to that command. Rarer slots are not scored."""
    import collections
    cnt = {i: collections.Counter() for i in INTENTS}
    tot = collections.Counter()
    for split in ("train", "devel"):
        for r in rows.get(split, []):
            if r["intent"] in cnt:
                tot[r["intent"]] += 1
                cnt[r["intent"]].update(set(slots(r["sentence_annotation"])))
    return {i: sorted(a for a, n in cnt[i].most_common(cap) if n >= share * max(1, tot[i])) for i in INTENTS}


def tools_for(rows):
    args = tool_args(rows)
    return [{"function": {"name": i, "description": d, "parameters": {
        "type": "OBJECT",
        "properties": {a: {"type": "STRING", "description": a.replace("_", " ")} for a in args[i]}}}}
        for i, d in INTENTS.items()]


def items(rows):
    args = tool_args(rows)
    out = []
    for r in rows["test"]:
        if r["intent"] not in INTENTS:
            continue
        rec = next((x["file"] for x in r["recordings"] if x["file"].endswith("-headset.flac")), None)
        if rec:
            out.append({"id": r["slurp_id"], "audio": rec, "text": r["sentence"], "intent": r["intent"],
                        "slots": {k: v for k, v in slots(r["sentence_annotation"]).items() if k in args[r["intent"]]}})
    return out


@app.function(timeout=3 * 3600, volumes={"/runs": vol}, cpu=4)
def fetch():
    """Downloads SLURP real audio once and keeps only the test headset files we score."""
    import tarfile
    want = {i["audio"] for i in items(load())}
    dst = pathlib.Path(ROOT) / "audio"
    dst.mkdir(parents=True, exist_ok=True)
    have = {p.name for p in dst.glob("*.flac")}
    if want <= have:
        return f"already have {len(want)} files"
    import urllib.request
    n = 0
    url = "https://zenodo.org/record/4274930/files/slurp_real.tar.gz"
    with urllib.request.urlopen(url) as resp, tarfile.open(fileobj=resp, mode="r|gz") as tf:
        for m in tf:
            name = m.name.rsplit("/", 1)[-1]
            if m.isfile() and name in want:
                (dst / name).write_bytes(tf.extractfile(m).read())
                n += 1
    vol.commit()
    return f"wanted {len(want)}, extracted {n}"


@app.function(gpu="H100", timeout=3 * 3600, volumes={"/runs": vol})
def bench(models: list, asr: str = "openai/whisper-small"):
    import random
    import sys

    import torch
    import librosa
    from transformers import AutoModelForCausalLM, AutoTokenizer, pipeline
    sys.path.insert(0, "/app")
    from mobile_actions_eval import extract_function_call, extract_qwen, to_qwen

    rows = load()
    tools = tools_for(rows)
    its = items(rows)
    adir = pathlib.Path(ROOT) / "audio"
    its = [i for i in its if (adir / i["audio"]).exists()]

    cache = pathlib.Path(ROOT) / f"asr_{asr.replace('/', '_')}.json"
    if cache.exists():
        hyp = json.loads(cache.read_text())
    else:
        asr_pipe = pipeline("automatic-speech-recognition", model=asr, device=0, torch_dtype=torch.float16)
        hyp = {}
        for k in range(0, len(its), 32):
            batch = its[k:k + 32]
            audio = [librosa.load(str(adir / i["audio"]), sr=16000)[0] for i in batch]
            for i, o in zip(batch, asr_pipe(audio, batch_size=32, generate_kwargs={"language": "en"})):
                hyp[str(i["id"])] = o["text"].strip()
        cache.write_text(json.dumps(hyp))
        vol.commit()

    def norm(s):
        return re.sub(r"[^a-z0-9 ]", " ", str(s).lower()).split()

    def f1(a, b):
        a, b = norm(a), norm(b)
        if not a or not b:
            return 0.0
        common = sum(min(a.count(w), b.count(w)) for w in set(a))
        if not common:
            return 0.0
        p, r = common / len(b), common / len(a)
        return 2 * p * r / (p + r)

    dev = ("Current date and time given in YYYY-MM-DDTHH:MM:SS format: 2026-01-15T10:00:00\n"
           "Day of week is Thursday\nYou are a model that can do function calling with the following functions\n")
    report = {"asr": asr, "n": len(its), "intents": len(INTENTS), "models": {}}
    for md in models:
        path = md if "/" in md else f"/runs/{md}/model"      # a hub id (e.g. Qwen/Qwen3-0.6B) or a run
        tok = AutoTokenizer.from_pretrained(path)
        tok.padding_side = "left"
        dt = torch.bfloat16 if torch.cuda.get_device_capability()[0] >= 8 else torch.float16
        model = AutoModelForCausalLM.from_pretrained(path, torch_dtype=dt).cuda().eval()
        is_q = "qwen" in model.config.model_type
        res = {}
        for src in ("gold_text", "asr"):
            prompts = []
            for i in its:
                t = list(tools)
                random.Random(i["id"]).shuffle(t)
                u = i["text"] if src == "gold_text" else hyp[str(i["id"])]
                msgs = [{"role": "developer", "content": dev}, {"role": "user", "content": u}]
                if is_q:
                    qm, qt = to_qwen({"messages": msgs, "tools": t})
                    prompts.append(tok.apply_chat_template(qm, tools=qt, tokenize=False, add_generation_prompt=True,
                                                           enable_thinking=False))
                else:
                    prompts.append(tok.apply_chat_template(msgs, tools=t, tokenize=False, add_generation_prompt=True))
            outs = []
            for k in range(0, len(prompts), 32):
                enc = tok(prompts[k:k + 32], return_tensors="pt", padding=True, add_special_tokens=False).to("cuda")
                with torch.no_grad():
                    g = model.generate(**enc, max_new_tokens=96, do_sample=False)
                outs += tok.batch_decode(g[:, enc.input_ids.shape[1]:], skip_special_tokens=False)
            fn = cmd = 0
            per = {}
            for i, o in zip(its, outs):
                calls = extract_qwen(o) if is_q else extract_function_call(o)
                c = calls[0]["function"] if calls else {"name": None, "arguments": {}}
                ok_fn = c["name"] == i["intent"]
                ok_cmd = ok_fn and all(f1(v, c["arguments"].get(k, "")) >= 0.5 for k, v in i["slots"].items())
                fn += ok_fn
                cmd += ok_cmd
                p = per.setdefault(i["intent"], [0, 0])
                p[0] += ok_cmd
                p[1] += 1
            res[src] = {"function": round(100 * fn / len(its), 2), "command": round(100 * cmd / len(its), 2),
                        "per_intent_command": {k: round(100 * a / b, 1) for k, (a, b) in sorted(per.items())}}
        report["models"][md] = res
        del model
        torch.cuda.empty_cache()
    wer_words = sum(len(norm(i["text"])) for i in its)
    report["asr_word_overlap"] = round(100 * sum(f1(i["text"], hyp[str(i["id"])]) * len(norm(i["text"])) for i in its) / wer_words, 1)
    out = pathlib.Path(ROOT) / f"report_{asr.replace('/', '_')}.json"
    out.write_text(json.dumps(report, indent=1))
    vol.commit()
    return report
