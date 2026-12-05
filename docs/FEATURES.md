# EDITH Feature Reference

A complete guide to what EDITH does and how to use each feature. For an overview, see the
[README](../README.md).

## Contents

1. [Superior Mode](#superior-mode)
2. [Talking to EDITH](#talking-to-edith)
3. [Controls: stem and head gestures](#controls-stem-and-head-gestures)
4. [Actions and connected services](#actions-and-connected-services)
5. [Work](#work)
6. [On the move](#on-the-move)
7. [Wellbeing](#wellbeing)
8. [Code by Voice](#code-by-voice)
9. [Laptop Link](#laptop-link)
10. [Voice Lines](#voice-lines)
11. [The AirPods tab](#the-airpods-tab)
12. [Settings](#settings)
13. [Models and on-device testing](#models-and-on-device-testing)

---

## Superior Mode

Superior Mode is EDITH's always-on state. Tap **Start EDITH** on the home screen to turn it on.

- EDITH listens through the AirPods microphones and keeps working with the screen locked and
  the phone in a pocket.
- The screen edge glows while EDITH is listening or thinking.
- When music starts in another app, EDITH keeps listening; stem presses go to the music app until
  it stops.
- To pause EDITH without turning it off, say "go to sleep", "goodnight" or "band ho ja".
  Wake it with "EDITH, wake up", or triple-press the stem.

## Talking to EDITH

| | |
|---|---|
| **Wake word** | "EDITH" or "Hey EDITH", followed by your request |
| **Follow-ups** | After the first request, keep talking without the wake word |
| **Interrupting** | Start speaking, or triple-press the stem, to cut a reply short |
| **Languages** | English and Hinglish recognition; replies in English or Hindi |
| **Voice** | Apple's voices, or the on-device neural voice (Kokoro) |
| **Confirmation** | Anything that sends, deletes or changes something outside the phone is read back first. Nod to confirm, shake to cancel |

## Controls: stem and head gestures

| Control | Action |
|---|---|
| Triple-press the stem | Talk to EDITH, or wake it |
| Double-press the stem | Stop whatever EDITH is doing |
| Double nod | Ask EDITH; during a briefing, ask about it |
| Shake | Stop, cancel or hang up |
| Tilt right and hold | Whisper Copilot: a suggested line |
| Tilt left and hold | Bookmark this moment in Total Recall |

Head gestures need AirPods Pro or AirPods Max. Sensitivity and left/right swapping are in
Settings.

## Actions and connected services

EDITH's action model turns a request into a single phone action.

| Service | Examples |
|---|---|
| **Web** | "Search the web for flights to Goa", "Who won the match last night?" (DuckDuckGo and Wikipedia) |
| **Calendar** | "What's on my calendar tomorrow?", "Add lunch with Priya at one" |
| **Reminders** | "Remind me to call Mum at six" |
| **Contacts and Mail** | "Email Priya that I'm running late": drafted, read back, sent after a nod |
| **Gmail** | "Any emails from the bank?" (with a connected Google account) |
| **Google Drive** | "Find my notes on the pitch deck", read from the top Google Doc |
| **Apple Music** | Play, pause and skip |
| **Siri and Shortcuts** | "Ask EDITH…" from Siri, Shortcuts or the Action button |

## Work

| Feature | What it does |
|---|---|
| **Whisper Copilot** | One suggested line in your ear when you need a reply. Modes: General, Meeting, Negotiation, Interview, Learning, Social. Optional auto-whisper when a question comes up |
| **Meeting Autopilot** | After a long conversation, a two-line recap and the action items, saved with a nod |
| **Meeting nudges** | A heads-up before meetings, including when to leave based on travel time |
| **Total Recall** | A searchable, on-device transcript of your day. Ask "What did Rahul say about the deadline?" in the app or by voice. Export from the Files app |
| **Bookmarks** | Mark an important moment by voice, button or a left tilt |
| **Speech Coach** | Tracks words per minute and filler words, with a discreet tone or a spoken cue |
| **Daily Briefing** | A spoken briefing of a set length, built from RSS feeds, web pages and your own Recall ("recall:yesterday"). Double nod to ask a question, shake to pause |

## On the move

| Feature | How to use it |
|---|---|
| **Listen and Learn** | Open a PDF or text file, or paste a web link, in **Settings › Learn While Walking**. Then say "continue reading", "pause reading", "explain that" or "summarise this paper". EDITH remembers where you stopped |
| **Walk Guide** | "Take me to the station" for spoken turn-by-turn walking directions; "stop navigation" to end |
| **Look** | "What's in front of me?" or "Read this sign" uses the camera to read text or describe a scene |
| **Translate** | "How do you say 'where is the station' in Japanese?", or "translator on in Hindi" for continuous translation. 19 languages, including Hindi, Punjabi, Urdu, Bengali, Tamil, Telugu, Marathi and Gujarati |
| **Place Notes** | "I parked on level 3" or "Remember this place: great coffee". Later: "Where did I park?" |

## Wellbeing

| Feature | How to use it |
|---|---|
| **Posture Coach** | "Posture on", "How's my posture?". Sit straight and say "I'm sitting straight now" to calibrate |
| **Sound Alerts** | "Sound alerts on". Doorbells, knocks, alarms, sirens, car horns, a crying baby or a barking dog, announced even with music playing |
| **Heart Rate** | "What's my heart rate?" reads the latest value from Apple Health |

## Code by Voice

Give a task to the coding agent running in your laptop's terminal, such as Claude Code or Codex,
without touching the keyboard. Uses [EDITH Desk](../desk/README.md).

1. Open the coding agent in a terminal on your laptop and leave that window focused.
2. Say "Tell Claude Code to add a login page", "Ask Codex to fix the failing test", or
   "In my terminal type git status".
3. EDITH types the task into the terminal and reads it back.
4. Double nod to run it (EDITH presses Enter), or shake to leave it unsent.

**Risky tasks need your voice.** If the task mentions deleting, overwriting, installing, or the
network (for example "remove", "install", "push", "deploy", "rm -rf"), a nod is not enough: say
"yes, run it" to confirm. Plain edits stay on the double nod. Confirmations expire after 15
seconds, and Claude Code's own approval prompts still apply to anything it then runs.

## Laptop Link

Control a Windows, macOS or Linux computer from EDITH over Wi-Fi with the
[EDITH Desk](../desk/README.md) companion.

- **Head mouse:** "laptop mouse on". Turn your head to move the pointer; double nod to click.
- **Voice:** "On my laptop open Chrome", "on my laptop type hello there", "next slide".
- Only a fixed list of commands runs. Nothing is executed from free text.

## Voice Lines

Talk to another assistant through your AirPods.

- "Connect me to Claude", "connect me to ChatGPT" or "connect me to Meta AI".
- "Disconnect", "hang up", or a head shake ends the call.
- With an API key in Settings, the conversation happens inside EDITH. Without one, EDITH opens
  that assistant's app.

## The AirPods tab

- **Live 3D AirPods** that follow your head in real time, using the AirPods motion sensors.
- **Tilt, Nod and Turn** angles, and **Recenter** to set what looking straight ahead means.
- **Connection:** the current audio route and microphone.
- **Posture:** time worn, time upright and time with the head tilted.
- **Today:** words heard, conversations, whispers, bookmarks and gestures.

## Settings

| Section | Options |
|---|---|
| **Brain** | Automatic, Apple on-device (free), or Claude with your API key. EDITH-Tiny action model on or off |
| **Keys** | Anthropic, OpenAI and Meta Llama API keys, stored in the iOS Keychain |
| **Google** | Sign in for Gmail and Drive |
| **Voice** | The assistant's name, voice, neural voice, greeting, follow-ups without the wake word |
| **Listening** | AirPods or iPhone microphone, recognition language, on-device recognition, saving to Total Recall, Meeting Autopilot, meeting nudges |
| **Companion** | Posture Coach, Sound Alerts, and Learn While Walking |
| **Coach** | Pace limit and spoken or tone cues |
| **Gestures** | Head gestures on or off, sensitivity, swapped tilt, stem control |
| **Laptop** | EDITH Desk address and pairing code |

## Models and on-device testing

- **EDITH-Tiny** (270M) is the action model the app uses today, when bundled with the build.
- **Apple's on-device model** is used when EDITH-Tiny is not present, as in public builds.
- **EarBench** in Settings runs the voice benchmark on your own iPhone, so you can compare the
  models on your device.

Model results and methodology are in the [README](../README.md#models-and-benchmarks).
