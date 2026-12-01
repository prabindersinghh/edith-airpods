# EDITH — an on-device AI agent for AirPods

Turn on **Superior Mode** and your AirPods become an assistant you talk to all day. It listens,
answers in your ear, and acts: searches, adds calendar events, sets reminders, drafts email,
plays music, reads to you on a walk, coaches your posture, and confirms anything important
with a nod of your head.

Speech recognition, the voice and the action model run on the iPhone. No server of ours.

## What it does

| | |
|---|---|
| Talk naturally | Say "EDITH, ..." or triple-press the stem; keep talking without a wake word |
| Act | Web search, calendar, reminders, email drafts, Google Drive, Apple Music, contacts |
| Confirm with your head | Nod to confirm, shake to cancel. Anything that changes something outside the phone asks first |
| Natural voice | On-device neural voice (Kokoro), English and Hindi |
| Whisper copilot | One useful line in your ear when you need a reply |
| Meeting autopilot | A two-line recap and its to-dos after a long conversation |
| Total Recall | A searchable, on-device transcript of your day |
| Posture coach | AirPods head motion notices when you slouch |
| Sound alerts | Doorbell, alarms, sirens, a baby crying: told to you even with music on |
| Translate | Live translation into your ear |
| Learn while walking | PDFs, notes and web pages read aloud, picks up where you stopped |
| Walk guide | Spoken walking directions |
| Look | Point the camera: EDITH reads text and describes the scene |
| Laptop link | Control your laptop by voice and head movement (`desk/`) |
| Siri and Shortcuts | "Ask EDITH ..." from Siri, Shortcuts or the Action button |

English and Hinglish.

## The action models

EDITH's actions come from small models we trained for this one job: turn what you say into the
right phone action.

| Benchmark | EDITH-Small (0.6B) | Comparison |
|---|---|---|
| Google Mobile Actions, 961-item eval, exact match | **94.2%** | Google's released FunctionGemma Mobile Actions model: 90.3% (reported in arXiv 2609.25373); Google's published figure: 85% |
| BFCL single-turn, 13 categories, unweighted mean, same harness for all | **70.1%** | Qwen3-0.6B 67.6%, Hammer2.1-0.5B 63.9%, xLAM-2-1B 63.0% |
| EarBench-Voice: right action from real speech (1,548 clips) | **87.2%** (full command 66.3%) | Qwen3-0.6B 13.8% (7.2%) |

EDITH-Tiny (270M) scores 91.8% on Mobile Actions.

How to read these numbers:
- BFCL here is our unweighted mean of the non-live and live single-turn categories, run with
  `bfcl-eval` on the same harness for every model. It is not the official leaderboard Overall,
  which also weights multi-turn and agentic tests. We compared against the models listed; newer
  sub-1B models (e.g. Qwen3.5-0.8B, LFM2.5-350M) have not been run on this harness yet.
- **EarBench-Voice** is new. It uses the close-talk headset recordings from SLURP's test split
  (Bastianelli et al., EMNLP 2020), passed through Whisper-small, over the 22 SLURP intents an
  earbud assistant performs. EDITH-Small trained on SLURP's separate train split; other models
  are scored zero-shot, so part of the gap is in-domain training. It is not comparable with
  results on the full SLURP benchmark.

Model weights are not published at this time. For research access, open an issue.

## Reproduce the scores

`eval/` holds the scoring scripts:
- `mobile_actions_eval.py`: Google's Mobile Actions eval with Google's exact-match scoring.
- `earbench_voice.py`: EarBench-Voice. It downloads SLURP's labels (CC BY 4.0) and test audio
  (CC BY-NC 4.0) from their sources; we redistribute neither.

## Install (no Mac needed)

1. Download `EDITH.ipa` from the latest green run of the **EDITH unsigned IPA** workflow.
2. Install it with [Sideloadly](https://sideloadly.io) and your Apple ID (Windows or Mac).
3. iPhone: Settings > General > VPN & Device Management > trust your Apple ID.
4. Open EDITH, allow microphone, speech recognition and motion, tap the reactor.

Needs an iPhone with Apple Intelligence (iPhone 15 Pro or newer) on iOS 26, and AirPods
(head gestures need AirPods Pro or Max). A free Apple ID re-signs every 7 days. Public builds
run without the EDITH action model and use Apple's on-device model instead.

## Build

GitHub Actions runs the unit tests, generates the Xcode project with XcodeGen, builds unsigned
with Xcode 26 and uploads `EDITH-ipa`.

## Privacy

Audio is never stored; only text, on the phone. Nothing leaves the device unless you use a web
search, Google, or a cloud voice line you set up. Recording people in conversation may need
their consent where you live.

## License

Apache 2.0. Built around AirPods Pro 3; not affiliated with Apple.
