# EDITH Desk

EDITH Desk lets EDITH on your iPhone control a Windows, macOS or Linux computer on the same
Wi-Fi network: move the pointer with your head, and run a fixed set of commands by voice.

## Requirements

- Python 3.9 or later
- [`pynput`](https://pypi.org/project/pynput/)
- The iPhone and the computer on the same network

## Setup

```sh
pip install pynput
python edith_desk.py
```

The script prints an address and a six-digit pairing code. In EDITH, open
**Settings › Laptop** and enter both. To keep the same code between runs, set the
`EDITH_DESK_CODE` environment variable.

On macOS, allow your terminal under **System Settings › Privacy & Security › Accessibility** so
it can move the pointer and press keys.

## Code by Voice

Keep a terminal with Claude Code, Codex or any shell focused on the laptop, then say "Tell Claude
Code to add a login page". EDITH types the task, reads it back, and presses Enter when you double nod. Tasks that delete,
overwrite, install or reach the network need a spoken "yes, run it" instead.

## Head mouse

Say "laptop mouse on". Turn your head to move the pointer, and double nod to click. Say
"laptop mouse off" to stop.

## Voice commands

Start with "On my laptop", for example "On my laptop open Chrome".

| Command | Result |
|---|---|
| `open <app>` | Chrome, Edge, VS Code, Notepad, Terminal, Files, Spotify, Calculator, Word, Excel, PowerPoint |
| `open <site>` | YouTube, Gmail, GitHub, Claude, ChatGPT, WhatsApp, Calendar, Drive |
| `search for <query>` | Opens a web search |
| `type <text>` | Types the text |
| `press <keys>` | For example "press control c" or "press enter" |
| `next slide`, `previous slide` | Arrow right and left |
| `scroll up`, `scroll down` | Scrolls |
| `copy`, `paste`, `undo`, `save` | Standard shortcuts |
| `new tab`, `close tab`, `switch window`, `show desktop`, `lock` | Window and browser control |
| `play`, `pause`, `volume up`, `volume down`, `mute` | Media keys |
| `click`, `double click`, `right click` | Mouse buttons |

## Security

- Every request must carry the pairing code.
- Only the commands above run. Nothing is executed from free text, and there is no shell access.
- Run EDITH Desk only on networks you trust, and stop it when you are done.
