#!/usr/bin/env python3
"""Walk through the faculty "Endorse us" flow on your own machine: form, emailed code, admin approval, public list.

    python3 tools/faculty-demo.py         # then open http://demo.localhost:4173/

Everything stays on this machine. The page is given its own config.js that points back at this server, which passes
database calls on to the LOCAL Supabase (port 54421) and stands in for the send-code function. The local database
has no Resend key, so no email can leave; the code email is kept in a local table (dev_outbox) instead and shown at
http://demo.localhost:4173/demo/inbox, and the code is printed here too. admin.html opens without signing in
(local test mode), so you can approve the endorsement under Settings > Faculty.

Needs the local database running (docker container supabase_db_uni_open_letter and the API on 54421) and brought up
to the newest migrations. On start it adds three local-only things to that database: the dev_admin_* supporter
functions from supabase/seed.sql, the dev_outbox table, and a deliver_support_code that writes the same email to
dev_outbox instead of posting it to Resend (made from the function's current definition, so the wording is whatever
the migrations say). Stop with Ctrl+C.
"""
import http.client, json, os, re, subprocess, sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

SITE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DB = "supabase_db_uni_open_letter"
API = ("127.0.0.1", 54421)
PORT = 4173
LOCAL_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH"  # the local publishable key, as in config.js
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.I)

# No Turnstile key: the page skips the bot check, and the stand-in below does not ask for one.
# dev (no sign-in, no code) only on the admin page, so the endorse window still asks for the emailed code.
# admin.html's own security rule lets it call only the local database's port, so it goes there directly.
CONFIG = ('(function(){var a=/admin/.test(location.pathname);window.OFF_CONFIG={url:a?"http://%s:%d":location.origin,key:"%s",dev:a};})();'
          % (API[0], API[1], LOCAL_KEY)).encode()

STRIP = """
<div id="demoStrip" style="position:fixed;right:12px;bottom:12px;z-index:2147483000;max-width:230px;padding:9px 13px;border-radius:6px;background:#14161c;border:1px solid #3a4152;color:#d9dce4;font:13px/1.45 -apple-system,system-ui,sans-serif;box-shadow:0 6px 24px rgba(0,0,0,.45)">
Local demo: nothing here reaches the live site and no email is sent.
<br><a href="/demo/inbox" target="demoInbox" style="color:#8fb0ff">Demo inbox</a>
<a href="/admin.html" target="demoAdmin" style="color:#8fb0ff;margin-left:10px">Admin</a>
<a href="/demo/reset" style="color:#8fb0ff;margin-left:10px">Start over</a>
</div>
<script>/* demo only: the strip is hidden behind the open window, so the code step gets a line of its own with the code and the email */
setInterval(function(){var step=document.getElementById("supCode"),dlg=document.getElementById("supDlg"),n=document.getElementById("demoCode");
  if(!step||!dlg||!dlg.open||step.hidden){if(n)n.remove();return;}
  fetch("/demo/inbox.json",{cache:"no-store"}).then(function(r){return r.json();}).then(function(m){m=m.filter(function(x){return x.code;})[0];if(!m)return;
    if(!n){n=document.createElement("p");n.id="demoCode";n.style.cssText="margin:18px 0 0;padding:9px 12px;border-radius:6px;background:#14161c;color:#d9dce4;font:13px/1.45 -apple-system,system-ui,sans-serif;text-align:center";step.appendChild(n);}
    n.innerHTML='Local demo: the code in the email is <b style="letter-spacing:2px">'+m.code+'</b>. <a href="/demo/inbox" target="demoInbox" style="color:#8fb0ff">See the email</a>';}).catch(function(){});},1000);
</script>
"""

INBOX ="""<!doctype html><meta charset="utf-8"><title>Demo inbox</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>body{margin:0;background:#101218;color:#d9dce4;font:15px/1.5 -apple-system,system-ui,sans-serif}
main{max-width:720px;margin:0 auto;padding:28px 18px 60px}h1{font-size:22px;margin:0 0 4px}p.note{color:#9aa1b2;margin:0 0 26px}
article{margin:0 0 30px}header{padding:0 2px 10px}header b{display:block;font-size:16px;color:#fff}header span{color:#9aa1b2;font-size:13px}
.code{display:inline-block;margin-left:8px;padding:1px 8px;border-radius:5px;background:#243252;color:#cfe0ff;font:600 14px ui-monospace,Menlo,monospace;letter-spacing:2px}
iframe{width:100%;border:0;border-radius:8px;background:#F4F3EE;display:block}a{color:#8fb0ff}</style>
<main><h1>Demo inbox</h1>
<p class="note">Emails the local site would have sent. They are kept here and never leave this machine. This page updates by itself.</p>
<div id="list"></div></main>
<script>
var seen=null;
function draw(mails){var box=document.getElementById("list");box.textContent="";
  if(!mails.length){box.innerHTML='<p class="note">Nothing yet. Fill in the Endorse us form on <a href="/" target="demoSite">the page</a> and the code email shows up here.</p>';return;}
  mails.forEach(function(m){var a=document.createElement("article"),h=document.createElement("header"),b=document.createElement("b"),s=document.createElement("span");
    b.textContent=m.mail.subject;if(m.code){var c=document.createElement("span");c.className="code";c.textContent=m.code;b.appendChild(c);}
    s.textContent="To "+(m.mail.to||[]).join(", ")+", "+new Date(m.at).toLocaleString()+(m.note?" ("+m.note+")":"");
    h.appendChild(b);h.appendChild(s);a.appendChild(h);
    var f=document.createElement("iframe");f.setAttribute("sandbox","allow-same-origin");f.srcdoc=m.mail.html;
    f.onload=function(){f.style.height=f.contentDocument.documentElement.scrollHeight+"px";};a.appendChild(f);box.appendChild(a);});}
function poll(){fetch("/demo/inbox.json",{cache:"no-store"}).then(function(r){return r.json();}).then(function(m){var k=JSON.stringify(m.map(function(x){return x.at;}));if(k!==seen){seen=k;draw(m);}}).catch(function(){});}
poll();setInterval(poll,2000);
</script>"""

INBOX_SQL = """
select coalesce(jsonb_agg(x order by x.at desc), '[]'::jsonb) from (
  select at, code, mail, null::text as note from public.dev_outbox
  union all
  select approved_at, null, public.support_thanks_email(name, title, uni) || jsonb_build_object('to', jsonb_build_array(email::text)),
         'the thank-you after approval: on the live site it goes out at 10am Eastern the next day'
  from public.supporters where approved_at is not null and verified_at is not null and not hidden
    and email::text in (select mail -> 'to' ->> 0 from public.dev_outbox)
) x;
"""

RESET_SQL = """
delete from public.supporters where email::text in (select mail -> 'to' ->> 0 from public.dev_outbox);
delete from public.confirm_sends where email in (select mail -> 'to' ->> 0 from public.dev_outbox);
truncate public.dev_outbox;
"""


def psql(sql):
    """Run SQL in the local database (as postgres, inside its container) and return what it printed."""
    out = subprocess.run(["docker", "exec", "-i", DB, "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1", "-qAt"],
                         input=sql.encode(), capture_output=True)
    if out.returncode:
        raise RuntimeError(out.stderr.decode().strip())
    return out.stdout.decode().strip()


def prepare():
    seed = open(os.path.join(SITE, "supabase", "seed.sql"), encoding="utf-8").read()
    block = re.search(r"create or replace function public\.dev_confirm_support.*?"
                      r"grant execute on function public\.dev_admin_supporters\(\)[^;]*;", seed, re.S)
    if not block:
        sys.exit("supabase/seed.sql no longer has the dev supporter functions this demo needs.")
    psql(block.group(0))
    # an older local database can lack newer dev_admin_* functions the admin page calls: add those from the seed too
    admin = open(os.path.join(SITE, "admin.html"), encoding="utf-8").read()
    have = set(psql("select proname from pg_proc where pronamespace = 'public'::regnamespace and proname like 'dev_%'").split())
    for name in sorted(set(re.findall(r'"(dev_[a-z_]+)"', admin)) - have):
        m = re.search(r"create (?:or replace )?function public\.%s\(([^)]*)\).*?\$\$;" % name, seed, re.S)
        if not m:
            sys.exit("supabase/seed.sql has no %s, which admin.html calls." % name)
        types = ", ".join(a.split()[1] for a in m.group(1).split(",") if a.strip())
        psql(m.group(0) + "\ngrant execute on function public.%s(%s) to anon, authenticated;" % (name, types))
    psql("create table if not exists public.dev_outbox (id bigserial primary key, at timestamptz not null default now(), code text, mail jsonb);"
         "alter table public.dev_outbox enable row level security;")
    d = psql("select pg_get_functiondef('public.deliver_support_code(text,text,text)'::regprocedure)")
    if "net.http_post" in d:
        d, a = re.subn(r"select decrypted_secret into k .*?limit 1;\s*if k is null or k = '' or p_to is null then return false; end if;",
                       "if p_to is null then return false; end if;", d, flags=re.S)
        d, b = re.subn(r"perform net\.http_post\(\s*url := 'https://api\.resend\.com/emails',\s*headers := [^\n]*\n\s*body := ",
                       "insert into public.dev_outbox (code, mail) values (p_code, ", d)
        if a != 1 or b != 1 or "resend" in d.replace("contact@ourfuturesfirst.org", "").lower():
            sys.exit("deliver_support_code has changed shape; this demo could not turn it into a local one. Nothing was changed.")
        psql(d)
    psql("notify pgrst, 'reload schema'")
    if psql("select count(*) from vault.decrypted_secrets where name = 'resend_api_key'") != "0":
        sys.exit("The local database has a Resend key, so it could send real email. Not starting.")


class Demo(SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def _send(self, body, ctype="application/json", status=200):
        if not isinstance(body, bytes):
            body = (body if isinstance(body, str) else json.dumps(body)).encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        return self.rfile.read(int(self.headers.get("Content-Length") or 0))

    def _proxy(self):
        """Database and sign-in calls go to the local Supabase, unchanged."""
        skip = {"host", "connection", "accept-encoding", "origin", "referer"}
        headers = {k: v for k, v in self.headers.items() if k.lower() not in skip}
        body = self._body() if self.command in ("POST", "PATCH", "PUT", "DELETE") else None
        try:
            c = http.client.HTTPConnection(*API, timeout=30)
            c.request(self.command, self.path, body=body, headers=headers)
            r = c.getresponse()
            data = r.read()
        except OSError:
            return self._send({"message": "The local database is not answering on port 54421."}, status=502)
        self.send_response(r.status)
        for k, v in r.getheaders():
            if k.lower() in ("content-type", "content-range", "content-profile", "location", "set-cookie"):
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _send_code(self):
        """The stand-in for the send-code function: no bot check, and the email lands in dev_outbox."""
        try:
            q = json.loads(self._body() or b"{}")
        except ValueError:
            q = {}
        token = str(q.get("token") or "")
        if q.get("signin") or not UUID.match(token):
            return self._send({"error": "bad_request"}, status=400)
        fn = "send_support_code" if q.get("support") else "send_confirm_code"
        try:
            out = json.loads(psql("select public.%s('%s'::uuid)" % (fn, token)) or "null")
        except (RuntimeError, ValueError):
            out = None
        if not out:
            return self._send({"error": "send"}, status=500)
        if q.get("support") and not out.get("error") and not out.get("verified"):
            last = psql("select code || ' ' || (mail -> 'to' ->> 0) from public.dev_outbox order by id desc limit 1")
            print("  code email:  %s   (see http://demo.localhost:%d/demo/inbox)" % (last, PORT), flush=True)
        self._send(out, status=200 if not out.get("error") else 429 if out["error"] == "slow_down" else 400)

    def _route(self):
        path = self.path.split("?")[0]
        if path.startswith(("/rest/v1/", "/auth/v1/")):
            return self._proxy()
        if path == "/functions/v1/send-code" and self.command == "POST":
            return self._send_code()
        if self.command != "GET":
            return self._send({"error": "not_here"}, status=404)
        if path == "/config.js":
            return self._send(CONFIG, "application/javascript")
        if path == "/demo/inbox":
            return self._send(INBOX, "text/html; charset=utf-8")
        if path == "/demo/inbox.json":
            return self._send(psql(INBOX_SQL) or "[]")
        if path == "/demo/reset":
            psql(RESET_SQL)
            print("  started over: demo endorsements and emails cleared", flush=True)
            self.send_response(302)
            self.send_header("Location", "/")
            return self.end_headers()
        if path in ("/", "/index.html"):
            page = open(os.path.join(SITE, "index.html"), encoding="utf-8").read()
            return self._send(page.replace("</body>", STRIP + "</body>", 1), "text/html; charset=utf-8")
        return SimpleHTTPRequestHandler.do_GET(self)

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = _route

    def do_OPTIONS(self):
        self.send_response(204)
        self.end_headers()


if __name__ == "__main__":
    try:
        prepare()
    except (RuntimeError, OSError) as e:
        sys.exit("Could not set up the local database: %s" % e)
    os.chdir(SITE)
    print("Faculty endorse demo (local database only, no email leaves this machine)")
    print("  page:   http://demo.localhost:%d/" % PORT)
    print("  inbox:  http://demo.localhost:%d/demo/inbox" % PORT)
    print("  admin:  http://demo.localhost:%d/admin.html   (Settings, then Faculty)" % PORT, flush=True)
    try:
        ThreadingHTTPServer(("127.0.0.1", PORT), Demo).serve_forever()
    except KeyboardInterrupt:
        pass
