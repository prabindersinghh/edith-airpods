<div align="center">

<img src="docs/images/banner.png" alt="EDITH: the assistant that lives in your AirPods" width="100%">

<br>
<br>

**Talk to your AirPods. EDITH listens, answers in your ear, and gets things done.**<br>
It runs on your iPhone, needs no server, and waits for a nod before it does anything that matters.

<br>

[![License](https://img.shields.io/badge/license-Apache%202.0-0A84FF?style=flat-square)](LICENSE)
[![iOS 26](https://img.shields.io/badge/iOS-26-111111?style=flat-square&logo=apple)](#-try-it-in-five-minutes)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white)](ios)
[![Runs on device](https://img.shields.io/badge/runs-on%20device-34C759?style=flat-square)](#-privacy)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-BF5AF2?style=flat-square)](CONTRIBUTING.md)

[**Try it**](#-try-it-in-five-minutes) ·
[**What it does**](#-what-it-does) ·
[**How it works**](#-how-it-works) ·
[**The models**](#-the-models) ·
[**FAQ**](#-faq) ·
[**Contribute**](#-contributing)

</div>

<br>

## 👋 Hi, this is EDITH

Your AirPods already have great microphones, motion sensors and a speaker in each ear. EDITH turns
them into an assistant you can talk to all day without taking your phone out of your pocket.

Ask it to add something to your calendar, read you a PDF on a walk, tell you who said what in
the last meeting, or warn you when you slouch. When a request would change something outside the
phone, like sending an email, EDITH reads it back and waits for you to **nod** (or **shake your
head** to cancel).

Everything that decides what to do runs on the iPhone. There is no EDITH cloud, no account, and
no audio is ever stored.

<br>

<div align="center">
<img src="docs/images/results.png" alt="EDITH-Small scores 94.2% on Google Mobile Actions, 71.5% on Berkeley function calling and 87.2% on EarBench-Voice" width="100%">

<sub>EDITH-Small, our 0.6B action model, against other small models. How each number was measured is in <a href="#-the-models">The models</a>.</sub>
</div>

<br>

## 🚀 Try it in five minutes

No Mac and no developer account needed.

1. Open the latest green run of **EDITH unsigned IPA** in [Actions](../../actions) and download
   `EDITH.ipa` from its artifacts.
2. Install it with [Sideloadly](https://sideloadly.io) (Windows or Mac) using your Apple ID.
3. On the iPhone, open **Settings › General › VPN & Device Management** and trust your Apple ID.
4. Open EDITH, allow the microphone, speech recognition and motion, then tap the reactor. 🎧

> [!NOTE]
> **You'll need** an iPhone with Apple Intelligence (iPhone 15 Pro or newer) on iOS 26 and a pair
> of AirPods. Head gestures need AirPods Pro or AirPods Max. Apps signed with a free Apple ID
> must be re-installed every 7 days.
>
> Public builds don't include the EDITH action model. They fall back to Apple's on-device model,
> so everything works, just with a less specialised brain.

<br>

## 💬 Things you can say

| You say | EDITH does |
|---|---|
| *"EDITH, remind me to call Mum at six"* | Adds a reminder |
| *"What did Rahul say about the deadline?"* | Searches today's on-device transcript |
| *"Read me the paper I saved this morning"* | Reads it aloud and remembers where you stopped |
| *"Email Priya that I'm running ten minutes late"* | Drafts it, reads it back, sends after your nod |
| *"What's in front of me?"* | Uses the camera to read text or describe the scene |
| *"Take me to the station"* | Spoken walking directions, turn by turn |

Say **"EDITH, …"** or triple-press the stem to start. Once you're talking, keep going: no wake
word between turns. English and Hinglish both work.

<br>

## ✨ What it does

<table>
<tr>
<td width="50%" valign="top">

### 🗣️ Everyday
- **Talk naturally**, no wake word between turns
- **Get things done**: web search, calendar, reminders, email drafts, Google Drive, Apple Music, contacts
- **Confirm with your head**: nod for yes, shake for no
- **A natural voice**: on-device neural TTS (Kokoro) in English and Hindi
- **Siri and Shortcuts**: "Ask EDITH…" from Siri or the Action button

</td>
<td width="50%" valign="top">

### 💼 At work
- **Whisper copilot**: one useful line in your ear when you need a reply
- **Meeting autopilot**: a two-line recap and the to-dos, saved with a nod
- **Total Recall**: a searchable, on-device transcript of your day
- **Speech coach**: gentle cues on pace and filler words
- **Laptop link**: run your laptop by voice and steer the cursor with your head ([`desk/`](desk))

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 🚶 On the move
- **Learn while walking**: PDFs, notes and web pages read aloud
- **Walk guide**: spoken turn-by-turn directions
- **Look**: point the camera and EDITH reads or describes
- **Translate**: live translation into your ear

</td>
<td width="50%" valign="top">

### 💚 Looking after you
- **Posture coach**: AirPods head tracking notices when you slouch
- **Sound alerts**: doorbells, alarms, sirens or a crying baby, even with music on
- **Heart rate**: your latest reading from Apple Health, on request
- **Place notes**: leave a note somewhere, hear it when you're back

</td>
</tr>
</table>

<p align="center">
  <img src="docs/images/pair_front.png" width="32%" alt="AirPods Pro, front">
  <img src="docs/images/case_open.png" width="32%" alt="AirPods Pro in their case">
  <img src="docs/images/single_R.png" width="32%" alt="AirPods Pro, right bud">
</p>

<br>

## 🧠 How it works

<table>
<tr>
<td width="62%" valign="top">

```mermaid
flowchart LR
    A["🎧 AirPods mic"] --> B["On-device speech<br>recognition"]
    B --> C{"Feature<br>router"}
    C -->|posture, read, walk, look…| D["Built-in features"]
    C -->|anything else| E["Action model<br>(on device)"]
    E --> F{"Changes<br>something?"}
    F -->|no| G["Do it"]
    F -->|yes| H["Ask, then wait<br>for a nod"]
    H --> G
    G --> I["🔊 Answer in your ear"]
```

</td>
<td width="38%" valign="top" align="center">
<img src="docs/images/cutaway_R.png" width="90%" alt="Inside AirPods Pro">
</td>
</tr>
</table>

1. **Listen.** Apple's on-device speech recognition, through the AirPods microphones.
2. **Route.** A fast rule-based router handles built-in features without touching a model.
3. **Decide.** A small on-device action model turns the request into one concrete phone action.
4. **Confirm.** The AirPods motion sensors read a nod or a shake.
5. **Speak.** A neural voice that runs on the phone answers in your ear.

<br>

## 📊 The models

EDITH's actions come from small models trained for one job: turning what you say into the right
phone action, fast enough to feel instant and small enough to live on the phone.

| Model | Size | Google Mobile Actions | Status |
|---|---|---|---|
| **EDITH-Small** | 0.6B (Qwen3-0.6B base) | **94.2%** | Coming to the app next |
| **EDITH-Tiny** | 270M (FunctionGemma base) | 91.8% | What the app runs today |
| FunctionGemma, Google's released Mobile Actions model | 270M | 90.3% | Reported in arXiv 2609.25373 |
| FunctionGemma, Google's published figure | 270M | 85% | |

> [!IMPORTANT]
> Model weights are **not** part of this repository. The app is fully open source; the EDITH
> models are not released. If you'd like research access, please open an issue.

**EDITH-Small against other small models**

| Benchmark | EDITH-Small | Compared with |
|---|---|---|
| BFCL single-turn, 13 categories, identical run for both | **71.5%** | Qwen3-0.6B 66.7% |
| BFCL single-turn, same metric, earlier checkpoint | **70.1%** | Qwen3-0.6B 67.6% · Hammer2.1-0.5B 63.9% · xLAM-2-1B 63.0% |
| EarBench-Voice, right action from real speech | **87.2%** (full command 66.3%) | Qwen3-0.6B 13.8% (7.2%) |

<details>
<summary><b>How to read these numbers</b> (worth a minute if you plan to quote them)</summary>
<br>

- **Mobile Actions** is Google's benchmark for on-device function calling: 961 evaluation items,
  scored with Google's exact-match code, unchanged. 94.2% is the highest published score we
  could find.
- **BFCL** is the Berkeley Function Calling Leaderboard. Our number is the unweighted mean of its
  13 non-live and live single-turn categories, run with `bfcl-eval` on the same harness for every
  model. It is **not** the official leaderboard Overall, which also weights multi-turn and agentic
  tests. EDITH-Small leads Qwen3-0.6B on 10 of the 13 categories and ties one. It is weaker at
  declining when no tool fits (live irrelevance 45.7% vs 79.8%), and we're working on that.
  Newer sub-1B models such as Qwen3.5-0.8B and LFM2.5-350M haven't been run on this harness yet.
- **EarBench-Voice** is a new benchmark we built for earbud assistants. It takes the close-talk
  headset recordings from SLURP's test split (Bastianelli et al., EMNLP 2020, 1,548 recordings),
  transcribes them with Whisper-small, and asks for the right action across the 22 SLURP intents
  an earbud assistant performs. EDITH-Small was trained on SLURP's separate train split while the
  other models are zero-shot, so part of the gap is in-domain training. It isn't comparable with
  results on the full SLURP benchmark.

</details>

**Reproduce them yourself.** [`eval/`](eval) has the scoring scripts:
[`mobile_actions_eval.py`](eval/mobile_actions_eval.py) runs Google's exact-match scoring, and
[`earbench_voice.py`](eval/earbench_voice.py) builds EarBench-Voice by downloading SLURP labels
(CC BY 4.0) and audio (CC BY-NC 4.0) from their sources. Nothing from SLURP is redistributed here.

<br>

## 🛠️ Build from source

The repo builds entirely in GitHub Actions, so you don't need a Mac to hack on it.

1. Fork the repo.
2. Change something under `ios/` and push, open a pull request, or start the **EDITH unsigned
   IPA** workflow by hand from the Actions tab. It runs the unit tests, generates the Xcode
   project with XcodeGen, builds with Xcode 26 and uploads an IPA.
3. Install the IPA as in [Try it](#-try-it-in-five-minutes).

Got a Mac? `brew install xcodegen`, then `cd ios && xcodegen` and open `EDITH.xcodeproj`.

```
ios/        the iPhone app (SwiftUI)
  App/      screens, features, services and the agent
  Core/     EdithCore: routing, gestures, speech metrics (unit-tested)
desk/       laptop companion for voice and head-mouse control
eval/       scoring scripts behind the published results
docs/       images
```

<br>

## 🤝 Contributing

EDITH is young, and there's a lot of room to make it better. Contributions of every size are
welcome, from a typo fix to a whole new feature.

**Good places to start**

- 🌍 **Languages**: help EDITH understand and speak more of them
- 🧭 **Router phrases**: add the ways *you* would ask for something, so more requests skip the model
- 🧪 **Tests**: `ios/Core` is plain Swift and easy to test
- 🐛 **Bugs**: anything that felt wrong while you used it, with steps to reproduce
- 🎨 **Design**: screenshots and ideas for making the app feel even more at home on iOS

Read [CONTRIBUTING.md](CONTRIBUTING.md) for the details, and please follow our
[Code of Conduct](CODE_OF_CONDUCT.md). Not sure where to begin? Open an issue and say hi.

<br>

## ❓ FAQ

<details>
<summary><b>Does it work with regular AirPods?</b></summary>
<br>
Yes for talking and listening. Nod and shake gestures and posture coaching need the head tracking in
AirPods Pro or AirPods Max. Built and tested on AirPods Pro 3.
</details>

<details>
<summary><b>Do I need a Mac or a paid developer account?</b></summary>
<br>
No. GitHub Actions builds the app and Sideloadly installs it with a free Apple ID. The only catch
is that free-account installs expire after 7 days, so you re-install weekly.
</details>

<details>
<summary><b>Does anything go to the cloud?</b></summary>
<br>
Speech recognition, the voice and the action model all run on the iPhone. Only features that
need the internet use it: web search, your Google account if you connect it, or a cloud voice you
choose to set up.
</details>

<details>
<summary><b>Why isn't EDITH-Small in the app yet?</b></summary>
<br>
It uses a different tool format from the one the app speaks today, so it needs some integration
work. That's next on the roadmap. Until then the app runs EDITH-Tiny in private builds and Apple's
on-device model in public builds.
</details>

<details>
<summary><b>Can I use the EDITH models in my own project?</b></summary>
<br>
The weights aren't released. Open an issue if you need research access and tell us a bit about
what you're building.
</details>

<details>
<summary><b>Is this made by Apple?</b></summary>
<br>
No. EDITH is an independent open-source project and isn't affiliated with or endorsed by Apple.
</details>

<br>

## 🔒 Privacy

Audio is never stored. Only text is kept, and only on your phone. Nothing leaves the device unless
you use web search, a Google account, or a cloud voice you set up yourself. Recording other
people may need their consent where you live, so please be kind and ask.

Found a security issue? Please report it privately, as described in [SECURITY.md](SECURITY.md).

<br>

## 🗺️ Roadmap

- [x] Superior Mode: hands-free assistant with nod and shake to confirm
- [x] Apple-style redesign
- [x] EDITH-Small: 94.2% on Google Mobile Actions
- [ ] EDITH-Small in the app
- [ ] Better at saying "no tool fits"
- [ ] Hinglish and Hindi EarBench-Voice, recorded through earbuds
- [ ] An official BFCL leaderboard submission

Have an idea? [Open a feature request](../../issues/new/choose).

<br>

## 🙏 Acknowledgements

EDITH stands on the work of many others: Google's FunctionGemma and Mobile Actions benchmark,
Qwen3, ToolACE, SLURP, the Berkeley Function Calling Leaderboard, Kokoro TTS, Whisper, and
Apple's MLX. Thank you.

<br>

## 📄 License

EDITH is released under the [Apache 2.0 License](LICENSE). AirPods renders in `docs/images` are
original artwork made for this project.

EDITH is an independent project, built around AirPods Pro 3. It is not affiliated with or
endorsed by Apple. AirPods, iPhone and Siri are trademarks of Apple Inc.

<br>

<div align="center">

If EDITH made you smile, a ⭐ helps other people find it.

<sub>Built by <a href="https://github.com/prabindersinghh">Prabinder Singh</a> and contributors.</sub>

</div>
