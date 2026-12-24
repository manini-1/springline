#!/usr/bin/env python3
"""Runs the built server against a made-up home folder and checks what it answers.

    scripts/check-live.py path/to/headroom

Nothing here touches your own agents, settings or Keychain: HOME, PATH and the data folder all point
into a temporary folder, and `codex` is a small script that answers like the real one.
"""
import datetime, json, os, pathlib, re, signal, socket, sqlite3, subprocess, sys, tempfile, time, urllib.error, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
BINARY = str(pathlib.Path(sys.argv[1]).resolve())
NOW = int(time.time())
failures = []


def check(name, got, want):
    ok = got == want
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f"\n      got  {got!r}\n      want {want!r}"))
    if not ok:
        failures.append(name)


def iso(t):
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")


def claude_line(rid, t, fresh=10, write=20, out=5, read=100, cwd="/Users/ada/work/storefront", model="claude-opus-5-6"):
    return json.dumps({"type": "assistant", "timestamp": iso(t), "sessionId": "s1", "cwd": cwd, "requestId": rid, "message": {
        "id": "msg_" + rid, "model": model, "role": "assistant", "content": [{"type": "text", "text": "SECRET PROMPT TEXT"}],
        "usage": {"input_tokens": fresh, "cache_creation_input_tokens": write, "output_tokens": out, "cache_read_input_tokens": read}}}) + "\n"


def codex_lines(t):
    yield json.dumps({"timestamp": iso(t), "type": "session_meta", "payload": {"id": "t1", "cwd": "/Users/ada/work/mobile-app"}}) + "\n"
    yield json.dumps({"timestamp": iso(t), "type": "token_usage_record", "payload": {"thread_id": "t1", "response_id": "r1", "model": "gpt-6",
        "usage": {"input_tokens": 1000, "cached_input_tokens": 900, "cache_write_input_tokens": 0, "output_tokens": 50, "reasoning_output_tokens": 30}}}) + "\n"


FAKE_CODEX = f"""#!/bin/sh
while read -r line; do case "$line" in *rateLimits/read*) echo '{json.dumps({"id": 2, "result": {"rateLimits": {
    "limitId": "codex", "planType": "plus",
    "primary": {"usedPercent": 82, "windowDurationMins": 300, "resetsAt": NOW + 9600},
    "secondary": {"usedPercent": 27, "windowDurationMins": 10080, "resetsAt": NOW + 400000}}}})}' ;; esac; done
"""


class Server:
    def __init__(self, home, port):
        self.home, self.port = home, port
        self.env = {"HOME": str(home), "PATH": f"{home}/bin:/usr/bin:/bin", "HEADROOM_PORT": str(port), "TZ": "UTC"}
        self.start()

    def start(self):
        self.proc = subprocess.Popen([BINARY, "serve"], env=self.env, stderr=subprocess.PIPE)
        self.proc.stderr.readline()
        self.client = (self.home / ".headroom/client-token").read_text()
        self.ingest = (self.home / ".headroom/ingest-token").read_text()

    def stop(self):
        self.proc.send_signal(signal.SIGTERM)
        return self.proc.wait(10)

    def ask(self, method, path, body=None, token=None):
        data = body if isinstance(body, bytes) or body is None else json.dumps(body).encode()
        req = urllib.request.Request(f"http://127.0.0.1:{self.port}{path}", data, method=method,
                                     headers={"Authorization": "Bearer " + (self.client if token is None else token), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                raw = r.read()
                return r.status, json.loads(raw) if raw else None
        except urllib.error.HTTPError as e:
            return e.code, None

    def cli(self, *args, stdin=b""):
        r = subprocess.run([BINARY, *args], env=self.env, input=stdin, capture_output=True, timeout=15)
        return r.returncode, r.stdout.decode()

    def totals(self, by="agent"):
        _, u = self.ask("GET", f"/v1/usage?from={NOW - 86400 * 30}&to={NOW + 3600}&by={by}&bucket=day")
        return {g["key"]: tuple(g["sum"][k] for k in ("fresh", "cache_write", "output", "cache_read")) for g in u["groups"]}


def until(what, seconds=12):
    end = time.time() + seconds
    while time.time() < end:
        got = what()
        if got:
            return got
        time.sleep(0.1)
    return what()


def main():
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        logs = home / ".claude/projects/-Users-ada-work-storefront"
        logs.mkdir(parents=True)
        log = logs / "s1.jsonl"
        last = claude_line("req_3", NOW - 60)
        # The first reply is written twice as it grows, and the last line is only half there.
        log.write_text(claude_line("req_1", NOW - 7200, out=1) + claude_line("req_1", NOW - 7200) + "not json\n" + claude_line("req_2", NOW - 3600) + last[:40])
        codex = home / ".codex/sessions/2026/12/24"
        codex.mkdir(parents=True)
        (codex / "rollout.jsonl").write_text("".join(codex_lines(NOW - 1800)))
        (home / "bin").mkdir()
        (home / "bin/codex").write_text(FAKE_CODEX)
        (home / "bin/codex").chmod(0o755)
        (home / ".local/share/opencode").mkdir(parents=True)
        db = sqlite3.connect(home / ".local/share/opencode/opencode.db")
        db.execute("CREATE TABLE session_v2 (id TEXT PRIMARY KEY, directory TEXT)")
        db.execute("CREATE TABLE session_message (id TEXT PRIMARY KEY, session_id TEXT, type TEXT, time_created INTEGER, data TEXT)")
        db.execute("INSERT INTO session_v2 VALUES ('o1', '/Users/ada/work/billing-api')")
        db.execute("INSERT INTO session_message VALUES ('m1','o1','assistant',?,?)", ((NOW - 900) * 1000, json.dumps({"model": {"id": "kimi-k3"},
            "time": {"completed": NOW * 1000}, "tokens": {"input": 300, "output": 40, "reasoning": 10, "cache": {"read": 700, "write": 0}}})))
        db.commit()
        db.close()
        (home / ".gemini/antigravity-cli").mkdir(parents=True)

        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        srv = Server(home, port)
        try:
            run(srv, home, log, last)
        finally:
            srv.proc.kill()
    print(f"\n{len(failures)} failed" if failures else "\nall passed")
    return 1 if failures else 0


def run(srv, home, log, last):
    folder = home / ".headroom"
    check("the data folder is private", oct(folder.stat().st_mode & 0o777), "0o700")
    check("the token file is private", oct((folder / "client-token").stat().st_mode & 0o777), "0o600")

    check("no token, no answer", srv.ask("GET", "/v1/now", token="")[0], 401)
    check("an agent's token can't read", srv.ask("GET", "/v1/now", token=srv.ingest)[0], 401)
    check("an agent's token can't change sources", srv.ask("PATCH", "/v1/sources/claude", {"enabled": True}, token=srv.ingest)[0], 401)
    check("an unknown source", srv.ask("PATCH", "/v1/sources/grok", {"enabled": True})[0], 404)
    check("a change that changes nothing", srv.ask("PATCH", "/v1/sources/claude", {"on": True})[0], 400)

    code, now = srv.ask("GET", "/v1/now")
    check("nothing is set up on first launch", (code, now["setup"], now["plans"]), (200, False, []))
    sources = srv.ask("GET", "/v1/sources")[1]
    check("every agent is found", [(s["id"], s["found"], s["enabled"]) for s in sources], [(i, True, False) for i in ("claude", "codex", "go", "agy")])

    claude = (ROOT / "fixtures/claude-status.json").read_bytes()
    check("a source that is off keeps nothing", (srv.ask("POST", "/v1/statusline", claude, srv.ingest)[0], srv.ask("GET", "/v1/now")[1]["plans"]), (204, []))

    stream = socket.create_connection(("127.0.0.1", srv.port))
    stream.sendall(f"GET /v1/stream HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer {srv.client}\r\n\r\n".encode())
    stream.settimeout(5)
    check("the stream opens", b"text/event-stream" in stream.recv(4096), True)

    for i in ("claude", "codex", "go", "agy"):
        srv.ask("PATCH", f"/v1/sources/{i}", {"enabled": True})
    check("the stream tells of a change", b"event: changed" in stream.recv(4096), True)

    want = {"claude": (20, 40, 10, 200), "codex": (100, 0, 50, 900), "go": (300, 0, 50, 700)}
    until(lambda: srv.totals() == want)
    check("tokens from the agents' files", srv.totals(), want)
    with open(log, "a") as f:
        f.write(last[40:])
    want["claude"] = (30, 60, 15, 300)
    until(lambda: srv.totals() == want, 15)
    check("a half-written line is read when it's whole", srv.totals(), want)
    check("tokens by project", sorted(srv.totals("project")), ["billing-api", "mobile-app", "storefront"])

    until(lambda: any(p["id"] == "codex" and p["limits"] for p in srv.ask("GET", "/v1/now")[1]["plans"]))
    plan = next(p for p in srv.ask("GET", "/v1/now")[1]["plans"] if p["id"] == "codex")
    check("Codex's limits", (plan["plan"], [(l["kind"], l["used"]) for l in plan["limits"]]), ("ChatGPT Plus", [("five_hour", 82.0), ("weekly", 27.0)]))

    own = home / "own.sh"
    own.write_text("#!/bin/sh\ncat >/dev/null\necho mine\n")
    check("the status line runs your own", srv.cli("statusline", "--", "sh", str(own), stdin=claude), (0, "mine\n"))
    srv.cli("statusline", "--from", "antigravity", stdin=(ROOT / "fixtures/antigravity-status.json").read_bytes())
    plans = {p["id"]: p for p in srv.ask("GET", "/v1/now")[1]["plans"]}
    check("Claude's limits, from its status line", [l["used"] for l in plans["claude"]["limits"]], [12.0, 64.0])
    check("Antigravity's limits, turned into used", len(plans["agy"]["limits"]), 4)

    before = srv.totals()
    code = [srv.ask("POST", "/v1/logs", (ROOT / f"fixtures/{f}.json").read_bytes(), srv.ingest)[0] for f in ("claude-logs", "codex-logs") * 2]
    after = srv.totals()
    check("telemetry is taken", (code, after["claude"] != before["claude"], after["codex"] != before["codex"]), ([200] * 4, True, True))
    srv.ask("POST", "/v1/logs", (ROOT / "fixtures/claude-logs.json").read_bytes(), srv.ingest)
    check("the same telemetry twice counts once", srv.totals(), after)
    check("telemetry that isn't JSON", srv.ask("POST", "/v1/logs", b"\x00\x01", srv.ingest)[0], 400)

    check("settings are kept", (srv.ask("PUT", "/v1/settings", {**srv.ask("GET", "/v1/settings")[1], "level": 65})[0], srv.ask("GET", "/v1/settings")[1]["level"]), (200, 65))
    code, lines = srv.ask("GET", "/v1/connect/claude")
    check("the lines to add for Claude", (code, lines["file"], srv.ingest in lines["text"], srv.client in lines["text"]), (200, "~/.claude/settings.json", True, False))
    check("OpenCode needs no lines", srv.ask("GET", "/v1/connect/go")[0], 404)
    check("an agent's token can't stop the server", srv.ask("POST", "/v1/stop", token=srv.ingest)[0], 401)
    check("the terminal shows limits", "Codex  ChatGPT Plus" in srv.cli("now")[1], True)
    check("the terminal shows tokens", "claude" in srv.cli("usage", "7", "agent")[1], True)

    check("the app can stop the server", (srv.ask("POST", "/v1/stop")[0], srv.proc.wait(5)), (204, 0))
    data = b"".join(p.read_bytes() for p in folder.iterdir())
    check("no prompt text in the data", b"SECRET" in data, False)
    check("no address in the data", re.findall(rb"[\w.+-]+@[\w-]+\.\w+", data), [])
    check("the data file is sound", sqlite3.connect(folder / "headroom.db").execute("PRAGMA integrity_check").fetchone()[0], "ok")
    check("a command with no server says so", srv.cli("now")[0], 1)
    srv.start()
    check("everything is still there after a restart", srv.totals(), after)


sys.exit(main())
