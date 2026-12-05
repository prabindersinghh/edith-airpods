<div align="center">

<img src="docs/images/banner.png" alt="EDITH. The assistant that lives in your AirPods." width="100%">

<br>
<br>

**An AI agent that turns AirPods Pro into a hands-free computer.**<br>
Speak naturally. EDITH answers in your ear, gets things done, and asks for a nod before it acts.

<br>

[![License](https://img.shields.io/badge/License-Apache%202.0-0071E3?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-iOS%2026-1D1D1F?style=flat-square&logo=apple&logoColor=white)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white)](ios)
[![Build](https://img.shields.io/github/actions/workflow/status/prabindersinghh/edith-airpods/ios.yml?branch=main&style=flat-square&label=Build)](../../actions)
[![Hugging Face](https://img.shields.io/badge/%F0%9F%A4%97%20Model-EDITH--Small-FFD21E?style=flat-square)](https://huggingface.co/prabindersinghh/EDITH-Small)
[![PRs](https://img.shields.io/badge/PRs-welcome-34C759?style=flat-square)](CONTRIBUTING.md)

[Overview](#overview) &nbsp;·&nbsp;
[Getting Started](#getting-started) &nbsp;·&nbsp;
[Features](#features) &nbsp;·&nbsp;
[Architecture](#architecture) &nbsp;·&nbsp;
[Models and Benchmarks](#models-and-benchmarks) &nbsp;·&nbsp;
[Contributing](#contributing)

</div>

<br>

## Overview

EDITH turns AirPods Pro into a hands-free assistant. It uses the microphones to listen, the motion
sensors to read a nod or a shake, and the speakers to answer, so you can get things done without
taking out your phone.

- **On-device.** Speech recognition, the voice and the action model run on the iPhone. There is
  no EDITH server and no account.
- **Confirmation by design.** Anything that sends, deletes or changes something outside the
  phone is read back first and waits for a nod.
- **Private.** Audio is never stored. Transcripts stay on the phone.
- **Open source.** The complete app is available under the Apache 2.0 License.

<br>

<div align="center">
<img src="docs/images/screens.png" alt="EDITH on iPhone: Superior Mode, live 3D AirPods, Total Recall and Daily Briefing" width="100%">
</div>

<br>

<div align="center">
<img src="docs/images/results.png" alt="EDITH-Small: 94.2% on Google Mobile Actions, 71.5% on Berkeley Function Calling, 87.2% on EarBench-Voice" width="100%">
<sub>Benchmark methodology is described in <a href="#models-and-benchmarks">Models and Benchmarks</a>.</sub>
</div>

<br>

## Contents

1. [Overview](#overview)
2. [Getting Started](#getting-started)
3. [Usage](#usage)
4. [Features](#features)
5. [Architecture](#architecture)
6. [Models and Benchmarks](#models-and-benchmarks)
7. [Building from Source](#building-from-source)
8. [Project Structure](#project-structure)
9. [Documentation](#documentation)
10. [Contributing](#contributing)
11. [Privacy and Security](#privacy-and-security)
12. [Roadmap](#roadmap)
13. [FAQ](#faq)
14. [Acknowledgements](#acknowledgements)
15. [License](#license)

<br>

## Getting Started

### Requirements

| | |
|---|---|
| **iPhone** | iPhone 15 Pro or later, with Apple Intelligence |
| **iOS** | iOS 26 or later |
| **AirPods** | Any AirPods. Head gestures require AirPods Pro or AirPods Max. Designed for AirPods Pro 3 |
| **Installer** | [Sideloadly](https://sideloadly.io) on Windows or macOS, and an Apple ID |

### Installation

A Mac and a paid developer account are not required.

1. Download `EDITH.ipa` from the [latest release](../../releases/latest).
2. Install it with Sideloadly, signing in with your Apple ID.
3. On the iPhone, go to **Settings › General › VPN & Device Management** and trust your Apple ID.
4. Turn on **Settings › Privacy & Security › Developer Mode** and restart when asked. iOS requires
   this for apps installed with Sideloadly.
5. Make sure **Settings › Apple Intelligence & Siri** is on.
6. Open EDITH and allow access to the microphone, speech recognition and motion.
7. Tap **Start EDITH** to turn on **Superior Mode**.

> [!NOTE]
> Apps signed with a free Apple ID expire after seven days and must be reinstalled.
> Public builds do not include the EDITH action model and use Apple's on-device model instead.

<br>

## Usage

Say **"EDITH"** followed by your request, or triple-press the AirPods stem. After the first
request, continue speaking without the wake word. EDITH understands English and Hinglish.

| Request | Result |
|---|---|
| "EDITH, remind me to call Mum at six." | Adds a reminder |
| "What did Rahul say about the deadline?" | Searches today's on-device transcript |
| "Read me the paper I saved this morning." | Reads it aloud and resumes where you stopped |
| "Email Priya that I'm running ten minutes late." | Drafts the email, reads it back, sends after a nod |
| "What's in front of me?" | Reads text or describes the scene through the camera |
| "Take me to the station." | Gives spoken, turn-by-turn walking directions |
| "Tell Claude Code to add a login page." | Types the task into your laptop's terminal and presses Enter after a nod |

<br>

## Features

22 features in three groups, the same as in the EDITH film.


#### Work, hands-free

| | Feature | |
|---|---|---|
| `01` | **Code through your AirPods** | Say "Tell Claude Code to…". EDITH types it into your terminal; nod to run it. Risky tasks need a spoken "yes, run it". Works with Codex or any CLI agent |
| `02` | **Call any AI** | "EDITH, get Claude on the line." Talk to Claude, ChatGPT or Meta Llama straight from your AirPods |
| `03` | **Whisper Copilot** | Put on the spot? EDITH whispers one line in your ear. Nobody else hears it |
| `04` | **Nod & shake** | EDITH reads it back first. Nod to send, shake to cancel. No screen, no tap |
| `05` | **Total Recall** | A searchable, on-device transcript of your day. "What did Rahul say about the deadline?" |
| `06` | **Meeting Autopilot** | After every meeting, a two-line recap and the action items, saved with a nod |
| `07` | **Speech Coach** | Discreet cues on pace and filler words while you present |
| `08` | **Laptop Link** | Turn your head to move the cursor, double nod to click. "Open Chrome." "Next slide." |
| `09` | **Actions** | Calendar, Reminders, Mail, Gmail, Drive, Music, Contacts and web search. Just ask |
| `10` | **Meeting heads-up** | "Your call starts in 10 minutes. Leave now, it's 25 minutes away." |

#### Move freely

| | Feature | |
|---|---|---|
| `11` | **Look** | Point your camera. EDITH reads text and describes the scene, in your ear |
| `12` | **Translate** | Live translation into your ear for signs, menus and conversations, in 19 languages |
| `13` | **Walk Guide** | Spoken turn-by-turn directions. Eyes up, phone away |
| `14` | **Listen & Learn** | PDFs, notes and web pages read aloud. It resumes where you stopped |
| `15` | **Daily Briefing** | Your day, calendar, mail and news, read to you while you walk |
| `16` | **Place Notes** | Leave a note at a place. EDITH plays it when you come back |

#### Always with you

| | Feature | |
|---|---|---|
| `17` | **Natural conversation** | Say "EDITH" once, then just keep talking. No wake word between turns |
| `18` | **Neural voice** | A natural on-device voice (Kokoro), in English and Hindi |
| `19` | **Siri & Shortcuts** | "Ask EDITH" from Siri, Shortcuts or the Action button |
| `20` | **Posture Coach** | AirPods head tracking spots a slouch, then a gentle chime |
| `21` | **Sound Alerts** | Doorbells, alarms, sirens and crying babies, even with music playing |
| `22` | **Heart Rate** | Ask for your latest reading from Apple Health |

Also: the live 3D AirPods view that follows your head, Bookmarks, sleep and wake by voice, and stem
controls. Every feature, with the phrases and gestures that trigger it, is in the
**[Feature Reference](docs/FEATURES.md)**.

<p align="center">
  <img src="docs/images/pair_front.png" width="32%" alt="AirPods Pro, front view">
  <img src="docs/images/case_open.png" width="32%" alt="AirPods Pro in the charging case">
  <img src="docs/images/single_R.png" width="32%" alt="AirPods Pro, right earbud">
</p>

<br>

## Architecture

<table>
<tr>
<td width="62%" valign="top">

```mermaid
flowchart LR
    A["AirPods microphones"] --> B["On-device speech<br>recognition"]
    B --> C{"Feature<br>router"}
    C -->|built-in features| D["Posture, Read,<br>Walk, Look, ..."]
    C -->|other requests| E["Action model<br>(on device)"]
    E --> F{"Changes something<br>outside the phone?"}
    F -->|no| G["Run"]
    F -->|yes| H["Read back and<br>wait for a nod"]
    H --> G
    G --> I["Spoken response"]
```

</td>
<td width="38%" valign="top" align="center">
<img src="docs/images/cutaway_R.png" width="90%" alt="AirPods Pro cutaway">
</td>
</tr>
</table>

| Stage | Implementation |
|---|---|
| **Listen** | Apple on-device speech recognition through the AirPods microphones |
| **Route** | A rule-based router handles built-in features without invoking a model |
| **Decide** | A small on-device action model maps the request to a single phone action |
| **Confirm** | AirPods motion sensors detect a nod or a shake |
| **Respond** | An on-device neural voice speaks the result |

<br>

## Models and Benchmarks

EDITH's actions are produced by small models trained for one task: mapping speech to the correct
phone action, quickly enough to feel instant and compactly enough to run on the phone.

| Model | Parameters | Google Mobile Actions | Availability |
|---|---|---|---|
| **EDITH-Small** | 0.6B (Qwen3-0.6B base) | **94.2%** | In integration |
| **EDITH-Tiny** | 270M (FunctionGemma base) | 91.8% | Used by the app today |
| FunctionGemma, Google's released Mobile Actions model | 270M | 90.3% | Reported in arXiv 2609.25373 |
| FunctionGemma, Google's published figure | 270M | 85% | |

> [!IMPORTANT]
> **EDITH-Small weights: releasing soon on [Hugging Face](https://huggingface.co/prabindersinghh/EDITH-Small).**
> The model card and full results are there now. Model weights are not part of this repository.

### Comparison with other small models

| Benchmark | EDITH-Small | Baselines |
|---|---|---|
| BFCL single-turn, 13 categories, identical run | **71.5%** | Qwen3-0.6B 66.7% |
| BFCL single-turn, same metric, earlier checkpoint | **70.1%** | Qwen3-0.6B 67.6% · Hammer2.1-0.5B 63.9% · xLAM-2-1B 63.0% |
| EarBench-Voice, correct function from speech | **87.2%** | Qwen3-0.6B 13.8% |
| EarBench-Voice, complete command from speech | **66.3%** | Qwen3-0.6B 7.2% |

### Methodology

- **Google Mobile Actions.** Google's benchmark for on-device function calling: 961 evaluation
  items, scored with Google's exact-match code, unmodified. 94.2% is the highest published
  result we are aware of.
- **Berkeley Function Calling Leaderboard (BFCL).** The unweighted mean of the 13 non-live and
  live single-turn categories, run with `bfcl-eval` on a single harness for every model. This is
  not the official leaderboard Overall score, which also weights multi-turn and agentic tests.
  EDITH-Small leads Qwen3-0.6B in 10 of 13 categories and ties one. It is weaker at declining
  when no tool applies (live irrelevance 45.7% vs 79.8%). Newer sub-1B models, including
  Qwen3.5-0.8B and LFM2.5-350M, have not yet been evaluated on this harness.
- **EarBench-Voice.** A new benchmark for earbud assistants. It uses the 1,548 close-talk headset
  recordings from the SLURP test split (Bastianelli et al., EMNLP 2020), transcribed with
  Whisper-small, across the 22 SLURP intents relevant to an earbud assistant. EDITH-Small was
  trained on the separate SLURP train split; baselines are evaluated zero-shot, so part of the
  difference reflects in-domain training. Results are not comparable with the full SLURP
  benchmark.

### Reproducing the results

See [eval/README.md](eval/README.md) for setup and commands.


| Script | Purpose |
|---|---|
| [`eval/mobile_actions_eval.py`](eval/mobile_actions_eval.py) | Google Mobile Actions with Google's exact-match scoring |
| [`eval/earbench_voice.py`](eval/earbench_voice.py) | Builds and scores EarBench-Voice. Downloads SLURP labels (CC BY 4.0) and audio (CC BY-NC 4.0) from their original sources; no SLURP data is redistributed |

<br>

## Building from Source

Every build runs in GitHub Actions, so development does not require a Mac.

1. Fork the repository, then open the **Actions** tab of your fork and enable workflows
   (GitHub turns them off in new forks).
2. Push a change under `ios/`, open a pull request, or run the **EDITH unsigned IPA** workflow
   manually from the Actions tab.
3. The workflow runs the unit tests, generates the Xcode project with XcodeGen, builds with
   Xcode 26 and uploads an unsigned IPA.
4. Install the IPA as described in [Installation](#installation).

On a Mac with Xcode 26:

```sh
brew install xcodegen
cd ios && xcodegen
open EDITH.xcodeproj
```

<br>

## Project Structure

```
edith-airpods/
├── ios/
│   ├── App/          SwiftUI app: screens, features, services, the agent and the 3D model
│   ├── Core/         EdithCore: routing, gestures and speech metrics, with unit tests
│   └── project.yml   XcodeGen project definition
├── desk/             EDITH Desk: laptop companion for voice and head-tracked cursor control
├── eval/             Scoring scripts for the published benchmark results
└── docs/
    ├── FEATURES.md   Complete feature reference
    └── images/       Artwork and screenshots used in this README
```

<br>

## Documentation

| Document | Contents |
|---|---|
| [Feature Reference](docs/FEATURES.md) | Every feature, with the phrases and gestures that trigger it |
| [EDITH Desk](desk/README.md) | Setting up the laptop companion and its commands |
| [Evaluation](eval/README.md) | Running the benchmark scripts |
| [Contributing Guide](CONTRIBUTING.md) | How to build, test and submit changes |
| [Security Policy](SECURITY.md) | Reporting vulnerabilities privately |
| [Code of Conduct](CODE_OF_CONDUCT.md) | Community standards |

<br>

## Contributing

Contributions are welcome, from documentation fixes to new features. Areas where help is
especially valuable:

| Area | Description |
|---|---|
| **Languages** | Recognition and responses in more languages |
| **Router phrases** | More ways of asking for built-in features, so fewer requests need the model |
| **Testing** | Unit tests for `ios/Core`, which is plain Swift |
| **Bug reports** | Issues with clear steps to reproduce, device and AirPods model |
| **Design** | Refinements that make the app feel native to iOS |

Please read the [Contributing Guide](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md)
before opening a pull request. For larger changes, open an issue first to discuss the approach.

<br>

## Privacy and Security

Audio is never stored. Only text is kept, and only on the device. Data leaves the iPhone only
when you use web search, connect a Google account, or configure a cloud voice. Recording other
people may require their consent in your jurisdiction.

To report a security vulnerability, follow the process in [SECURITY.md](SECURITY.md). Please do
not open a public issue.

<br>

## Roadmap

- [x] Superior Mode, with nod and shake confirmation
- [x] Native iOS design
- [x] EDITH-Small: 94.2% on Google Mobile Actions
- [x] Live 3D AirPods model
- [ ] EDITH-Small in the app
- [ ] Improved handling of requests no tool can serve
- [ ] Hindi and Hinglish EarBench-Voice, recorded through earbuds
- [ ] Official BFCL leaderboard submission

Feature requests are welcome through [Issues](../../issues/new/choose).

<br>

## FAQ

<details>
<summary><b>Does EDITH work with AirPods other than AirPods Pro?</b></summary>
<br>
Yes, for conversation and audio. Head gestures and Posture Coach require the head tracking in
AirPods Pro or AirPods Max. EDITH is designed and tested on AirPods Pro 3.
</details>

<details>
<summary><b>Is a Mac or a paid Apple Developer account required?</b></summary>
<br>
No. Download the app from Releases and install it with Sideloadly and a free Apple ID. Installs made
with a free Apple ID must be renewed every seven days.
</details>

<details>
<summary><b>Does any data go to the cloud?</b></summary>
<br>
Speech recognition, the voice and the action model run on the iPhone. Only features that require
the internet use it: web search, a connected Google account, or a cloud voice you configure.
</details>

<details>
<summary><b>When will EDITH-Small be available in the app?</b></summary>
<br>
EDITH-Small uses a different tool format from the app's current schema and is being integrated
next. Until then, private builds use EDITH-Tiny and public builds use Apple's on-device model.
</details>

<details>
<summary><b>Can the EDITH models be used in other projects?</b></summary>
<br>
EDITH-Small's weights are releasing soon on
<a href="https://huggingface.co/prabindersinghh/EDITH-Small">Hugging Face</a>. Follow the page to be notified.
</details>

<details>
<summary><b>The app won't open after installing. What should I check?</b></summary>
<br>
<ul>
<li><b>"Untrusted Developer":</b> trust your Apple ID in Settings › General › VPN & Device Management.</li>
<li><b>"Developer Mode Required":</b> turn on Settings › Privacy & Security › Developer Mode and restart.</li>
<li><b>It worked last week:</b> apps signed with a free Apple ID expire after seven days. Reinstall with Sideloadly.</li>
</ul>
</details>

<details>
<summary><b>EDITH says Apple Intelligence is not available.</b></summary>
<br>
Public builds use Apple's on-device model. It needs an iPhone 15 Pro or later on iOS 26, with
Apple Intelligence turned on in Settings and its model fully downloaded (keep the phone on Wi-Fi
and charging). EDITH shows the exact reason under Settings › Brain.
</details>

<details>
<summary><b>How do I use Code by Voice?</b></summary>
<br>
Run <a href="desk/README.md">EDITH Desk</a> on your laptop, pair it in Settings › Laptop, open
Claude Code or Codex in a terminal and keep that window focused. Then say "Tell Claude Code to …".
</details>

<details>
<summary><b>Found a bug?</b></summary>
<br>
Please <a href="../../issues/new/choose">open an issue</a> with your iPhone, iOS version and
AirPods model. It helps a lot.
</details>

<details>
<summary><b>Is EDITH affiliated with Apple?</b></summary>
<br>
No. EDITH is an independent open-source project and is not affiliated with or endorsed by Apple.
</details>

<br>

## Acknowledgements

EDITH builds on Google's FunctionGemma and Mobile Actions benchmark, Qwen3, ToolACE, SLURP, the
Berkeley Function Calling Leaderboard, Kokoro TTS, Whisper and Apple's MLX.

<br>

## License

Released under the [Apache 2.0 License](LICENSE). The 3D AirPods renders in `docs/images` (other than the banner) are
original artwork created for this project.

EDITH is an independent project and is not affiliated with, sponsored or endorsed by Apple Inc.
AirPods, iPhone and Siri are trademarks of Apple Inc., registered in the U.S. and other countries.

<br>

<div align="center">
<sub>Designed and built by <a href="https://github.com/prabindersinghh">Prabinder Singh</a> and contributors.</sub>
</div>
