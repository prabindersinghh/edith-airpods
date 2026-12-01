"""Score any model on Google's Mobile Actions eval split (961 items), exact match.

The scoring (extract_function_call, score) is Google's, unchanged in behaviour. Works for
FunctionGemma-format models and, with EDITH_BASE containing "qwen", Qwen-format models.

    python mobile_actions_eval.py --model path/or/hub-id [--qwen]
"""
import argparse
import json
import os
import re
import time

import torch
from huggingface_hub import hf_hub_download
from transformers import AutoModelForCausalLM, AutoTokenizer

QWEN = "qwen" in os.environ.get("EDITH_BASE", "").lower()
ATTN = "sdpa" if QWEN else "eager"

def _lower_types(x):
    if isinstance(x, dict):
        return {k: (v.lower() if k == "type" and isinstance(v, str) else _lower_types(v)) for k, v in x.items()}
    if isinstance(x, list):
        return [_lower_types(v) for v in x]
    return x


def to_qwen(row):
    """Same row, in the shape Qwen's chat template expects: system role, JSON-schema tools,
    OpenAI-style tool_calls. Content is unchanged."""
    msgs = []
    for m in row["messages"]:
        m = dict(m)
        if m["role"] == "developer":
            m["role"] = "system"
        if m.get("tool_calls"):
            m["content"] = ""
            m["tool_calls"] = [{"type": "function", "function": c["function"]} for c in m["tool_calls"]]
        msgs.append(m)
    tools = [{"type": "function", "function": _lower_types(t["function"])} for t in row["tools"]]
    return msgs, tools


def extract_qwen(model_output):
    out = []
    for raw in re.findall(r"<tool_call>(.*?)</tool_call>", model_output, re.DOTALL):
        try:
            c = json.loads(raw.strip())
            out.append({"function": {"name": c["name"],
                                     "arguments": {k: v if isinstance(v, str) else json.dumps(v) if isinstance(v, (dict, list)) else str(v)
                                                   for k, v in (c.get("arguments") or {}).items()}}})
        except (ValueError, KeyError, TypeError, AttributeError):
            continue
    return out


def load_rows():
    path = os.environ.get("MOBILE_ACTIONS") or hf_hub_download(
        repo_id="google/mobile-actions", filename="dataset.jsonl", repo_type="dataset")
    return [json.loads(l) for l in open(path, encoding="utf-8")]


def extract_function_call(model_output):
    results = []
    for raw_call in re.findall(r"<start_function_call>(.*?)<end_function_call>", model_output, re.DOTALL):
        if not raw_call.strip().startswith("call:"):
            continue
        try:
            pre_brace, args_segment = raw_call.split("{", 1)
            name = pre_brace.replace("call:", "").strip()
            args_content = args_segment.strip()
            if args_content.endswith("}"):
                args_content = args_content[:-1]
            arguments = {m.group("key").strip(): m.group("value") for m in re.finditer(
                r"(?P<key>[^:,]*?):<escape>(?P<value>.*?)<escape>", args_content, re.DOTALL)}
            results.append({"function": {"name": name, "arguments": arguments}})
        except ValueError:
            continue
    return results


def score(target_fc, output_fc):
    tn = [fc["function"]["name"] for fc in target_fc]
    on = [fc["function"]["name"] for fc in output_fc]
    ta = [dict(sorted(fc["function"]["arguments"].items())) for fc in target_fc]
    oa = [dict(sorted(fc["function"]["arguments"].items())) for fc in output_fc]
    return tn == on, (tn == on and ta == oa)


def prompt_completion(tok, row):
    if QWEN:
        msgs, tools = to_qwen(row)
        kw = dict(tools=tools, tokenize=False, enable_thinking=False)
        full = tok.apply_chat_template(msgs, add_generation_prompt=False, **kw)
        prompt = tok.apply_chat_template(msgs[:-1], add_generation_prompt=True, **kw)
        assert full.startswith(prompt), "chat template: prompt is not a prefix of the full text"
        return prompt, full[len(prompt):]
    full = tok.apply_chat_template(row["messages"], tools=row["tools"], tokenize=False, add_generation_prompt=False)
    prompt = tok.apply_chat_template(row["messages"][:-1], tools=row["tools"], tokenize=False, add_generation_prompt=True)
    return prompt, full[len(prompt):]


@torch.no_grad()
def evaluate(model_path, rows, run, batch=16):
    tok = AutoTokenizer.from_pretrained(model_path)
    tok.padding_side = "left"
    model = AutoModelForCausalLM.from_pretrained(model_path, attn_implementation=ATTN,
                                                 torch_dtype=torch.float32).cuda().eval()
    ev = [r for r in rows if r["metadata"] == "eval"]
    prompts = [prompt_completion(tok, r)[0] for r in ev]
    outs = []
    t0 = time.time()
    for i in range(0, len(prompts), batch):
        enc = tok(prompts[i:i + batch], return_tensors="pt", padding=True, add_special_tokens=False).to("cuda")
        gen = model.generate(**enc, max_new_tokens=160, do_sample=False)
        outs += tok.batch_decode(gen[:, enc.input_ids.shape[1]:], skip_special_tokens=False)
    secs = time.time() - t0
    per_tool, misses, ok, names_ok = {}, [], 0, 0
    for r, o in zip(ev, outs):
        target = r["messages"][2].get("tool_calls") or []
        got = extract_qwen(o) if QWEN else extract_function_call(o)
        n_ok, all_ok = score(target, got)
        tool = target[0]["function"]["name"] if target else "(text)"
        t = per_tool.setdefault(tool, [0, 0])
        t[1] += 1
        if all_ok:
            ok += 1
            t[0] += 1
        else:
            misses.append({"user": r["messages"][1]["content"], "want": target, "got": got, "raw": o[:300]})
        names_ok += n_ok
    res = {
        "run": run, "model": model_path, "n": len(ev),
        "accuracy": round(100 * ok / len(ev), 2),
        "right_function": round(100 * names_ok / len(ev), 2),
        "per_tool": {k: round(100 * v[0] / v[1], 1) for k, v in per_tool.items()},
        "seconds": round(secs, 1), "misses": misses,
    }
    os.makedirs("results", exist_ok=True)
    json.dump(res, open(f"results/mobile_actions_{run}.json", "w"), indent=1)
    print(f"MOBILE ACTIONS [{run}] accuracy {res['accuracy']}%  right function {res['right_function']}%  "
          f"per tool {res['per_tool']}")
    for m in misses[:12]:
        print("  MISS", m["user"][:90], "| want", json.dumps(m["want"])[:160], "| got", json.dumps(m["got"])[:160])
    return res

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True)
    ap.add_argument("--qwen", action="store_true", help="the model uses Qwen's chat format")
    ap.add_argument("--name", default="model")
    a = ap.parse_args()
    if a.qwen:
        QWEN, ATTN = True, "sdpa"
    evaluate(a.model, load_rows(), a.name)
