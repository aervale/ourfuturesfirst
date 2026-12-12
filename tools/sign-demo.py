#!/usr/bin/env python3
"""See what the one-click "Sign the statement" link from an email does, on your own machine, without signing anything.

    python3 tools/sign-demo.py            # then open http://demo.localhost:4173/?sign=demo
    python3 tools/sign-demo.py --name "Your Name" --uni MIT --dom mit.edu

It serves the site from this folder on port 4173 and stands in for the database on port 54421. The page is given
its own config.js that points at the stand-in, whatever address you open it by, so it can never reach the real
database. Open it as demo.localhost (not plain localhost) to see it as visitors do: the page shows its developer
panels on plain localhost. What the stand-in does:
  - the public, read-only numbers (board, switches, names...) are read once from the live site, exactly as any
    visitor's browser reads them. If that fails it uses a few made-up ones.
  - sign_with_key answers "signed" with a made-up entry. NOTHING is written anywhere: no signature, no visit, no event.
  - every other call (anything that would write) gets an empty answer and goes nowhere.
Stop it with Ctrl+C. Do not run `supabase start` at the same time: both want port 54421.
"""
import argparse, json, os, re, threading, urllib.request, uuid
from functools import partial
from http.server import BaseHTTPRequestHandler, SimpleHTTPRequestHandler, ThreadingHTTPServer

READS = {"board", "page_switches", "recent_signups", "all_names", "supporters_list", "discord_counts"}
FALLBACK = {
    "page_switches": {"who": True, "list": True, "about": True, "launch": True, "letter": True, "ticker": True, "discord": True,
                      "faculty": True, "results": True, "sharing": True, "feedback": False, "countdown": True, "discord_count": False},
    "recent_signups": {"unis": 3, "hours": 24, "people": 12},
    "discord_counts": {"uni": 3, "total": 40},
    "supporters_list": [],
    "all_names": [{"uni": "MIT", "info": "Undergraduate", "lead": False, "name": "Sample A.", "comment": ""},
                  {"uni": "Yale", "info": "Graduate student", "lead": False, "name": "Sample B.", "comment": ""}],
    "board": {"total": 120, "named": 2,
              "demo": {"role": {"Undergraduate": 90, "Graduate student": 30}, "year": {"Freshman": 30, "Sophomore": 30, "Junior": 20, "Senior": 10},
                       "major": [["Computer Science", 20], ["Mathematics", 10]]},
              "unis": [{"n": 60, "x": 908, "y": 167, "day": 15, "key": "mit.edu", "name": "MIT", "named": 1},
                       {"n": 40, "x": 884, "y": 198, "day": 18, "key": "yale.edu", "name": "Yale", "named": 1},
                       {"n": 20, "x": 715, "y": 405, "day": 21, "key": "gatech.edu", "name": "Georgia Tech", "named": 0}],
              "people": [{"uni": "MIT", "info": "Undergraduate", "lead": False, "name": "Sample A.", "comment": ""},
                         {"uni": "Yale", "info": "Graduate student", "lead": False, "name": "Sample B.", "comment": ""}],
              "answers": {}},
}


def live_config(site):
    """The hosted project's address and publishable key, as written in config.js (both are public)."""
    try:
        text = open(os.path.join(site, "config.js"), encoding="utf-8").read()
        urls = re.findall(r'url:"(https://[a-z0-9]+\.supabase\.co)"', text)
        keys = re.findall(r'key:"(sb_publishable_[A-Za-z0-9_-]+)"', text)
        return (urls[-1], keys[-1]) if urls and keys else (None, None)
    except OSError:
        return (None, None)


class Api(BaseHTTPRequestHandler):
    live = (None, None)
    entry = {}
    cache = {}
    lock = threading.Lock()
    offline = False

    def log_message(self, fmt, *args):
        pass

    def _send(self, body, status=200):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PATCH, DELETE, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", self.headers.get("Access-Control-Request-Headers", "*"))
        self.send_header("Access-Control-Max-Age", "600")
        self.end_headers()

    def do_GET(self):
        self._send([] if "/rest/" in self.path else {})

    def read(self, name, raw):
        key = name + raw.decode("utf-8", "replace")
        with self.lock:
            if key in self.cache:
                return self.cache[key]
        answer = None
        url, pub = self.live
        if url and not self.offline:
            try:
                req = urllib.request.Request(url + "/rest/v1/rpc/" + name, data=raw or b"{}", method="POST",
                                             headers={"apikey": pub, "Authorization": "Bearer " + pub, "Content-Type": "application/json"})
                with urllib.request.urlopen(req, timeout=8) as r:
                    answer = json.loads(r.read().decode())
            except Exception as e:  # no network, or the live site is busy: made-up numbers instead
                print("  (could not read %s from the live site: %s; using made-up numbers)" % (name, e))
        if answer is None:
            answer = FALLBACK.get(name)
        if name == "page_switches" and isinstance(answer, dict):
            answer = dict(answer, launch=True)
        with self.lock:
            self.cache[key] = answer
        return answer

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        m = re.search(r"/rest/v1/rpc/([a-z_]+)", self.path)
        name = m.group(1) if m else ""
        if name in READS:
            return self._send(self.read(name, raw))
        if name == "sign_with_key":
            print("  Sign button pressed: answering 'signed' (nothing was written anywhere)")
            return self._send({"entry": self.entry, "already": False})
        if name == "get_interest":
            return self._send(self.entry)
        if name == "signer_number":
            board = self.read("board", b"")
            return self._send((board or {}).get("total", 120) + 1 if isinstance(board, dict) else 121)
        if name:
            print("  (ignored: %s)" % name)
        return self._send(None)

    do_PATCH = do_DELETE = do_POST


class Site(SimpleHTTPRequestHandler):
    api_port = 54421

    def log_message(self, fmt, *args):
        pass

    def _text(self, body, kind):
        data = body.encode()
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/config.js":   # never the real one: always the stand-in database
            return self._text('window.OFF_CONFIG={url:"http://127.0.0.1:%d",key:"sb_publishable_demo",turnstile:"1x00000000000000000000BB"};' % self.api_port, "application/javascript")
        if path == "/geo":
            return self._text("{}", "application/json")
        return super().do_GET()


def main():
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--site", default=here, help="folder holding index.html (default: this repository)")
    ap.add_argument("--port", type=int, default=4173)
    ap.add_argument("--api-port", type=int, default=54421)
    ap.add_argument("--name", default="Alex Student")
    ap.add_argument("--uni", default="MIT")
    ap.add_argument("--dom", default="mit.edu")
    ap.add_argument("--offline", action="store_true", help="never read the live site; made-up numbers only")
    a = ap.parse_args()
    Api.live = live_config(a.site)
    Api.offline = a.offline
    Api.entry = {"token": str(uuid.uuid4()), "ref": "demo0000", "name": a.name, "email": "demo@" + a.dom, "uni": a.uni, "dom": a.dom,
                 "role": "an undergraduate", "year": "Sophomore", "title": "", "major": "", "phone": "", "sms_ok": False,
                 "letter": "", "comment": "", "concern": "", "answers": {}, "spread": [], "chain": {}, "invited": 0, "invites": 0,
                 "downstream": 0, "signed": True, "verified": True, "show_name": True, "show_info": True}
    api = ThreadingHTTPServer(("127.0.0.1", a.api_port), Api)
    Site.api_port = a.api_port
    site = ThreadingHTTPServer(("127.0.0.1", a.port), partial(Site, directory=a.site))
    threading.Thread(target=api.serve_forever, daemon=True).start()
    print("Sign-link demo. Nothing here writes to the real site.")
    print("Open: http://demo.localhost:%d/?sign=demo" % a.port)
    try:
        site.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
