"""EDITH Desk: lets EDITH on your iPhone control this computer over Wi-Fi.

  * Head mouse: turn your head (AirPods) to move the pointer; double-nod to click.
  * Voice: "on my laptop open chrome", "on my laptop type hello there", "next slide".

Run:   pip install pynput
       python edith_desk.py
Then enter the address and pairing code it prints in EDITH > Settings > Laptop.
Only commands from this fixed list run. Nothing is executed from free text.
"""
import json
import os
import platform
import secrets
import socket
import subprocess
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import quote_plus

from pynput.keyboard import Controller as Keys, Key
from pynput.mouse import Button, Controller as Mouse

PORT = 8765
CODE = os.environ.get("EDITH_DESK_CODE") or f"{secrets.randbelow(10**6):06d}"
mouse, keys = Mouse(), Keys()
SYSTEM = platform.system()

APPS = {  # spoken name -> how to open it
    "chrome": ("chrome", "Google Chrome", "google-chrome"),
    "edge": ("msedge", "Microsoft Edge", "microsoft-edge"),
    "vs code": ("code", "Visual Studio Code", "code"), "vscode": ("code", "Visual Studio Code", "code"),
    "notepad": ("notepad", "TextEdit", "gedit"), "terminal": ("wt", "Terminal", "gnome-terminal"),
    "explorer": ("explorer", "Finder", "nautilus"), "files": ("explorer", "Finder", "nautilus"),
    "spotify": ("spotify", "Spotify", "spotify"), "calculator": ("calc", "Calculator", "gnome-calculator"),
    "word": ("winword", "Microsoft Word", "libreoffice"), "excel": ("excel", "Microsoft Excel", "libreoffice"),
    "powerpoint": ("powerpnt", "Microsoft PowerPoint", "libreoffice"),
}
SITES = {"youtube": "https://youtube.com", "gmail": "https://mail.google.com", "github": "https://github.com",
         "claude": "https://claude.ai", "chatgpt": "https://chatgpt.com", "whatsapp": "https://web.whatsapp.com",
         "calendar": "https://calendar.google.com", "drive": "https://drive.google.com"}
KEYNAMES = {"enter": Key.enter, "escape": Key.esc, "tab": Key.tab, "space": Key.space, "backspace": Key.backspace,
            "delete": Key.delete, "up": Key.up, "down": Key.down, "left": Key.left, "right": Key.right,
            "control": Key.ctrl, "ctrl": Key.ctrl, "alt": Key.alt, "shift": Key.shift,
            "command": Key.cmd, "windows": Key.cmd, "home": Key.home, "end": Key.end,
            "page down": Key.page_down, "page up": Key.page_up}


def tap(*ks):
    for k in ks:
        keys.press(k)
    for k in reversed(ks):
        keys.release(k)


def cmd_key():
    return Key.cmd if SYSTEM == "Darwin" else Key.ctrl


def open_app(name):
    name = name.strip().lower()
    if name in SITES:
        webbrowser.open(SITES[name])
        return f"Opening {name}."
    if name in APPS:
        win, mac, linux = APPS[name]
        try:
            if SYSTEM == "Windows":
                subprocess.Popen(["cmd", "/c", "start", "", win], shell=False)
            elif SYSTEM == "Darwin":
                subprocess.Popen(["open", "-a", mac])
            else:
                subprocess.Popen([linux])
            return f"Opening {name}."
        except OSError:
            return f"I couldn't open {name}."
    return f"I don't know how to open {name} yet."


def run(text):
    t = text.strip().lower().rstrip(".")
    if t.startswith("open "):
        return open_app(t[5:])
    if t.startswith(("search for ", "search ", "google ")):
        q = t.split(" ", 2)[-1] if t.startswith("search for ") else t.split(" ", 1)[1]
        webbrowser.open("https://www.google.com/search?q=" + quote_plus(q))
        return f"Searching for {q}."
    if t.startswith("type "):
        keys.type(text.strip()[5:])
        return "Typed."
    if t.startswith("press "):
        parts = [KEYNAMES.get(p) or (p if len(p) == 1 else None) for p in t[6:].replace("+", " ").split()]
        if None in parts or not parts:
            return "I don't know that key."
        tap(*parts)
        return "Pressed."
    simple = {
        "next slide": lambda: tap(Key.right), "previous slide": lambda: tap(Key.left),
        "scroll down": lambda: mouse.scroll(0, -5), "scroll up": lambda: mouse.scroll(0, 5),
        "copy": lambda: tap(cmd_key(), "c"), "paste": lambda: tap(cmd_key(), "v"), "undo": lambda: tap(cmd_key(), "z"),
        "save": lambda: tap(cmd_key(), "s"), "new tab": lambda: tap(cmd_key(), "t"), "close tab": lambda: tap(cmd_key(), "w"),
        "play": lambda: tap(Key.media_play_pause), "pause": lambda: tap(Key.media_play_pause),
        "volume up": lambda: tap(Key.media_volume_up), "volume down": lambda: tap(Key.media_volume_down),
        "mute": lambda: tap(Key.media_volume_mute), "click": lambda: mouse.click(Button.left),
        "double click": lambda: mouse.click(Button.left, 2), "right click": lambda: mouse.click(Button.right),
        "switch window": lambda: tap(Key.alt if SYSTEM != "Darwin" else Key.cmd, Key.tab),
        "show desktop": lambda: tap(Key.cmd, "d") if SYSTEM == "Windows" else None,
        "lock": lambda: (subprocess.Popen(["rundll32.exe", "user32.dll,LockWorkStation"]) if SYSTEM == "Windows"
                         else subprocess.Popen(["pmset", "displaysleepnow"]) if SYSTEM == "Darwin"
                         else subprocess.Popen(["loginctl", "lock-session"])),
    }
    for phrase, action in simple.items():
        if t == phrase or t == phrase + " please":
            action()
            return "Done."
    return "I can open apps and sites, search, type, press keys, scroll, change slides, control media and lock the screen."


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.headers.get("X-Edith-Code") != CODE:
            self.send_response(403)
            self.end_headers()
            return
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        say = run(str(body.get("text", "")))
        out = json.dumps({"say": say}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def log_message(self, *a):
        pass


def udp_loop():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("0.0.0.0", PORT))
    while True:
        data, _ = s.recvfrom(256)
        parts = data.decode(errors="ignore").split()
        if len(parts) < 3 or parts[1] != CODE:
            continue
        if parts[0] == "M" and len(parts) == 4:
            mouse.move(int(parts[2]), int(parts[3]))
        elif parts[0] == "C":
            mouse.click(Button.left, 2 if parts[2] == "2" else 1)


def local_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


if __name__ == "__main__":
    threading.Thread(target=udp_loop, daemon=True).start()
    print(f"EDITH Desk running.\n  Laptop address: {local_ip()}\n  Pairing code:   {CODE}\n"
          "Enter both in EDITH > Settings > Laptop. Ctrl+C to stop.")
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
