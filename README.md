<div align="center">

<img src="docs/images/hero_cutaway.png" alt="EDITH on AirPods Pro" width="340">

# EDITH

### The assistant that lives in your AirPods.

Talk to it all day. It listens, answers in your ear, and gets things done,<br>
then waits for a nod before it does anything that matters.

[![License](https://img.shields.io/badge/license-Apache%202.0-0A84FF)](LICENSE)
![iOS 26](https://img.shields.io/badge/iOS-26-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)
![On-device](https://img.shields.io/badge/runs-on%20device-34C759)
![Models](https://img.shields.io/badge/models-EDITH--Tiny%20%C2%B7%20EDITH--Small-5E5CE6)

</div>

<br>

<table>
<tr>
<td align="center" width="33%"><h2>94.2%</h2>Google Mobile Actions<br><sub>highest published score we found</sub></td>
<td align="center" width="33%"><h2>71.5%</h2>Berkeley function calling<br><sub>vs 66.7% for Qwen3-0.6B, same run</sub></td>
<td align="center" width="33%"><h2>87.2%</h2>right action from real speech<br><sub>EarBench-Voice, 1,548 recordings</sub></td>
</tr>
</table>

<sub>Scores are for EDITH-Small, our 0.6B action model. See <a href="#the-models">The models</a> for exactly how they were measured.</sub>

---

## Superior Mode

Tap the reactor and your AirPods become an assistant you can talk to without reaching for your
phone. Speech recognition, the voice, and the decision about what to do all happen on the iPhone.
There is no EDITH server.

<p align="center">
  <img src="docs/images/pair_front.png" width="31%" alt="AirPods Pro, front">
  <img src="docs/images/case_open.png" width="31%" alt="AirPods Pro in their case">
  <img src="docs/images/single_R.png" width="31%" alt="AirPods Pro, right bud">
</p>

## What it does

**Everyday**

| | |
|---|---|
| **Talk naturally** | Say "EDITH, ..." or triple-press the stem. Keep talking, no wake word needed between turns |
| **Get things done** | Web search, calendar, reminders, email drafts, Google Drive, Apple Music, contacts |
| **Confirm with your head** | Nod to confirm, shake to cancel. Anything that changes something outside the phone asks first |
| **A natural voice** | On-device neural voice (Kokoro) in English and Hindi |
| **Siri and Shortcuts** | "Ask EDITH ..." from Siri, Shortcuts or the Action button |

**At work**

| | |
|---|---|
| **Whisper copilot** | One useful line in your ear when you need a reply |
| **Meeting autopilot** | A two-line recap and the to-dos after a long conversation, saved with a nod |
| **Total Recall** | A searchable, on-device transcript of your day: "what did Rahul say about the deadline?" |
| **Speech coach** | Gentle cues on pace and filler words while you talk |
| **Laptop link** | Run your laptop by voice and move the cursor with your head ([`desk/`](desk)) |

**On the move**

| | |
|---|---|
| **Learn while walking** | PDFs, notes and web pages read aloud, picking up where you stopped |
| **Walk guide** | Spoken turn-by-turn walking directions |
| **Look** | Point the camera: EDITH reads the text and describes the scene |
| **Translate** | Live translation into your ear |

**Looking after you**

| | |
|---|---|
| **Posture coach** | AirPods head tracking notices when you slouch |
| **Sound alerts** | Doorbells, alarms, sirens or a crying baby, told to you even with music on |
| **Heart rate** | Your latest reading from Apple Health, on request |
| **Place notes** | Leave a note at a place; hear it when you are back |

English and Hinglish.

---

## How it works

```mermaid
flowchart LR
    A["AirPods mic"] --> B["On-device speech<br>recognition"]
    B --> C{"Feature<br>router"}
    C -->|posture, read, walk, look...| D["Built-in features"]
    C -->|anything else| E["Action model<br>(on device)"]
    E --> F{"Changes something?"}
    F -->|no| G["Do it"]
    F -->|yes| H["Ask, then wait<br>for a nod"]
    H --> G
    G --> I["Answer in your ear"]
```

<p align="center">
  <img src="docs/images/cutaway_R.png" width="30%" alt="Inside AirPods Pro">
</p>

- **Listen.** Apple's on-device speech recognition, with the AirPods microphone.
- **Route.** A fast rule-based router handles the built-in features without touching a model.
- **Decide.** A small on-device action model turns the request into one concrete phone action.
- **Confirm.** Head gestures from the AirPods motion sensors: nod for yes, shake for no.
- **Speak.** A neural voice that runs on the phone.

---

## The models

EDITH's actions come from small models trained for one job: turning what you say into the right
phone action, fast enough to feel instant and small enough to run on the phone.

| Model | Size | Google Mobile Actions |
|---|---|---|
| **EDITH-Small** | 0.6B (Qwen3-0.6B base) | **94.2%** |
| **EDITH-Tiny** | 270M (FunctionGemma base) | 91.8% |
| FunctionGemma, Google's released Mobile Actions model | 270M | 90.3%, reported in arXiv 2609.25373 |
| FunctionGemma, Google's published figure | 270M | 85% |

The app ships with EDITH-Tiny today. EDITH-Small is our strongest model and is being brought to
the app next. **Model weights are not part of this repository.** For research access, open an
issue.

### EDITH-Small against other small models

| Benchmark | EDITH-Small | Comparison |
|---|---|---|
| BFCL single-turn, 13 categories, unweighted mean, identical run for both | **71.5%** | Qwen3-0.6B 66.7% |
| BFCL single-turn, same metric, earlier checkpoint | **70.1%** | Qwen3-0.6B 67.6%, Hammer2.1-0.5B 63.9%, xLAM-2-1B 63.0% |
| EarBench-Voice, right action from speech | **87.2%** (full command 66.3%) | Qwen3-0.6B 13.8% (7.2%) |

<details>
<summary><b>How to read these numbers</b></summary>
<br>

- **Mobile Actions** is Google's benchmark for on-device function calling. 961 evaluation
  items, scored with Google's exact-match code, unchanged.
- **BFCL** is the Berkeley Function Calling Leaderboard. Ours is the unweighted mean of its 13
  non-live and live single-turn categories, run with `bfcl-eval` on the same harness for every
  model. It is not the official leaderboard Overall, which also weights multi-turn and agentic
  tests. EDITH-Small leads Qwen3-0.6B on 10 of the 13 categories. It is weaker at declining when
  no tool fits (live irrelevance 45.7% vs 79.8%), which we are working on. Newer sub-1B models
  such as Qwen3.5-0.8B and LFM2.5-350M have not been run on this harness yet.
- **EarBench-Voice** is a new benchmark we built for earbud assistants. It takes the close-talk
  headset recordings from SLURP's test split (Bastianelli et al., EMNLP 2020), transcribes them
  with Whisper-small, and asks the model for the right action across the 22 SLURP intents an
  earbud assistant performs. EDITH-Small was trained on SLURP's separate train split; the other
  models are scored zero-shot, so part of the gap is in-domain training. It is not comparable
  with results on the full SLURP benchmark.

</details>

### Reproduce the scores

[`eval/`](eval) holds the scoring scripts.

| Script | What it measures |
|---|---|
| [`mobile_actions_eval.py`](eval/mobile_actions_eval.py) | Google Mobile Actions with Google's exact-match scoring |
| [`earbench_voice.py`](eval/earbench_voice.py) | EarBench-Voice. Downloads SLURP labels (CC BY 4.0) and audio (CC BY-NC 4.0) from their sources; nothing is redistributed here |

---

## Install

No Mac needed.

1. Download `EDITH.ipa` from the latest green run of **EDITH unsigned IPA** in
   [Actions](../../actions).
2. Install it with [Sideloadly](https://sideloadly.io) and your Apple ID, from Windows or Mac.
3. On the iPhone: **Settings > General > VPN & Device Management**, and trust your Apple ID.
4. Open EDITH, allow the microphone, speech recognition and motion, then tap the reactor.

**Needs:** an iPhone with Apple Intelligence (iPhone 15 Pro or newer) on iOS 26, and AirPods.
Head gestures need AirPods Pro or AirPods Max. A free Apple ID re-signs every 7 days.
Public builds run without the EDITH action model and use Apple's on-device model instead.

## Build

GitHub Actions runs the unit tests, generates the Xcode project with XcodeGen, builds unsigned
with Xcode 26 and uploads the IPA. Push to `main` to start a build.

## Repository

```
ios/        the iPhone app (SwiftUI)
  App/      screens, features, services, the agent
  Core/     EdithCore: routing, gestures, speech metrics (unit-tested)
desk/       laptop companion for voice and head-mouse control
eval/       scoring scripts behind the published results
docs/       images
```

## Privacy

Audio is never stored. Only text is kept, and only on the phone. Nothing leaves the device unless
you use web search, a Google account, or a cloud voice line you set up yourself. Recording other
people may need their consent where you live.

## Roadmap

- EDITH-Small in the app
- Hinglish and Hindi EarBench-Voice, recorded through earbuds
- Better at saying no when no action fits
- An official BFCL leaderboard submission

## Acknowledgements

Google's FunctionGemma and Mobile Actions benchmark, Qwen3, ToolACE, SLURP, the Berkeley Function
Calling Leaderboard, Kokoro TTS, and Apple's MLX.

## License

[Apache 2.0](LICENSE). EDITH is an independent project, built around AirPods Pro 3. It is not
affiliated with or endorsed by Apple. AirPods is a trademark of Apple Inc.
