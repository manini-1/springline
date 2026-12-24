#!/usr/bin/env python3
"""Runs the built server against a made-up home folder and checks what it answers.

    scripts/check-live.py path/to/headroom

Nothing here touches your own agents, settings or Keychain: HOME, PATH and the data folder all point
into a temporary folder, and `codex`, `claude` and `agy` are small scripts that answer like the real ones.
"""
import datetime, json, os, pathlib, re, signal, socket, sqlite3, subprocess, sys, tempfile, time, urllib.error, urllib.request

try:
    from compression import zstd
except ImportError:
    sys.exit("check-live.py needs Python 3.14 or newer, for its Zstandard packer")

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


def old_codex_lines(thread, t, replies):
    """The form before `token_usage_record`: the last reply and the total so far, each told twice."""
    yield json.dumps({"timestamp": iso(t), "type": "session_meta", "payload": {"id": thread, "cwd": "/Users/ada/work/attic"}}) + "\n"
    yield json.dumps({"timestamp": iso(t), "type": "turn_context", "payload": {"cwd": "/Users/ada/work/attic", "model": "gpt-5"}}) + "\n"
    total = [0, 0, 0]
    for i, r in enumerate(replies):
        total = [a + b for a, b in zip(total, r)]
        use = lambda n: {"input_tokens": n[0], "cached_input_tokens": n[1], "output_tokens": n[2], "total_tokens": n[0] + n[2]}
        line = json.dumps({"timestamp": iso(t + i), "type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": use(total), "last_token_usage": use(r)}}}) + "\n"
        yield line + line


FAKE_CODEX = f"""#!/bin/sh
while read -r line; do case "$line" in *rateLimits/read*) echo '{json.dumps({"id": 2, "result": {"rateLimits": {
    "limitId": "codex", "planType": "plus",
    "primary": {"usedPercent": 82, "windowDurationMins": 300, "resetsAt": NOW + 9600},
    "secondary": {"usedPercent": 27, "windowDurationMins": 10080, "resetsAt": NOW + 400000}}}})}' ;; esac; done
"""


# Claude Code answers with 41% and 63%. It notes how it was started, and `claude.out` breaks it.
FAKE_CLAUDE = f"""#!/bin/sh
echo "$PWD|$CLAUDE_CODE_PLUGIN_CACHE_DIR|$LEAK|$*" >> "$HOME/claude.log"
while read -r line; do case "$line" in *get_usage*)
  if [ -e "$HOME/claude.out" ]; then echo '{json.dumps({"type": "control_response", "response": {"subtype": "success", "request_id": "2", "response": {"rate_limits": None}}})}'
  else echo '{json.dumps({"type": "control_response", "response": {"subtype": "success", "request_id": "2", "response": {"subscription_type": "pro", "rate_limits": {
    "five_hour": {"utilization": 41, "resets_at": iso(NOW + 9600)}, "seven_day": {"utilization": 63, "resets_at": iso(NOW + 400000)}}}}})}'; fi ;; esac; done
"""

FAKE_AGY = f"""#!/bin/sh
echo "$*" >> "$HOME/agy.log"
[ "$1" = --version ] && {{ echo 1.6.4; exit; }}
sleep 1
[ -e "$HOME/agy.out" ] && {{ echo 'Please sign in to view account usage.' >&2; exit 1; }}
echo '{json.dumps({"status": "SUCCESS", "command": {"name": "usage", "data": {"groups": [{"name": "Gemini Models", "buckets": [
    {"id": "gemini-weekly", "window": "weekly", "remaining_fraction": 0.4, "reset_time": iso(NOW + 400000)},
    {"id": "gemini-5h", "window": "5h", "remaining_fraction": 1, "reset_time": "1970-01-01T00:00:00Z"}]}]}}})}'
"""


def num(field, n):
    out = b""
    for x in (field << 3, n):
        while x > 127:
            out += bytes([x & 127 | 128])
            x >>= 7
        out += bytes([x])
    return out


def msg(field, *parts):
    """A protobuf field with a message or text in it."""
    body = b"".join(p.encode() if isinstance(p, str) else p for p in parts)
    head = num(field, len(body))
    return bytes([head[0] | 2]) + head[1:] + body


def counts(field, rid, fresh, out, read):
    return msg(field, num(1, 1535), num(2, fresh), num(3, out), num(5, read), num(9, 1), msg(11, rid))


def conversation(path, calls, wal=False):
    """Antigravity's file for one conversation: each call is in both of its tables."""
    path.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(path)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE IF NOT EXISTS trajectory_metadata_blob (id TEXT PRIMARY KEY, data BLOB)")
    db.execute("CREATE TABLE IF NOT EXISTS gen_metadata (idx INTEGER PRIMARY KEY, data BLOB)")
    db.execute("CREATE TABLE IF NOT EXISTS steps (idx INTEGER PRIMARY KEY, metadata BLOB, step_payload BLOB)")
    db.execute("INSERT OR IGNORE INTO trajectory_metadata_blob VALUES ('main', ?)", (msg(1, msg(1, "file:///Users/ada/work/garden")),))
    for rid, t, fresh, out, read in calls:
        db.execute("INSERT INTO gen_metadata (data) VALUES (?)", (msg(1, msg(1, "SECRET PROMPT TEXT"), counts(4, rid, fresh, out, read), msg(19, "gemini-neon")),))
        db.execute("INSERT INTO steps (metadata, step_payload) VALUES (?, 'SECRET PROMPT TEXT')", (msg(1, num(1, t)) + msg(4, "SECRET TOOL CALL ada@example.com") + counts(9, rid, fresh, out, read),))
    db.commit()
    if wal:
        return db
    db.close()


class Server:
    def __init__(self, home, port):
        self.home, self.port = home, port
        self.env = {"HOME": str(home), "PATH": f"{home}/bin:/usr/bin:/bin", "HEADROOM_PORT": str(port), "TZ": "UTC", "USER": "ada", "TMPDIR": str(home), "LEAK": "leaked"}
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

    def totals(self, by="agent", every=False):
        _, u = self.ask("GET", f"/v1/usage?from=0&to={NOW + 3600}&by={by}" if every else f"/v1/usage?from={NOW - 86400 * 30}&to={NOW + 3600}&by={by}&bucket=day")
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
        for name, text in (("codex", FAKE_CODEX), ("claude", FAKE_CLAUDE), ("agy", FAKE_AGY)):
            (home / "bin" / name).write_text(text)
            (home / "bin" / name).chmod(0o755)
        (home / ".local/share/opencode").mkdir(parents=True)
        db = sqlite3.connect(home / ".local/share/opencode/opencode.db")
        db.execute("CREATE TABLE session_v2 (id TEXT PRIMARY KEY, directory TEXT)")
        db.execute("CREATE TABLE session_message (id TEXT PRIMARY KEY, session_id TEXT, type TEXT, time_created INTEGER, data TEXT)")
        db.execute("INSERT INTO session_v2 VALUES ('o1', '/Users/ada/work/billing-api')")
        db.execute("INSERT INTO session_message VALUES ('m1','o1','assistant',?,?)", ((NOW - 900) * 1000, json.dumps({"model": {"id": "kimi-k3"},
            "time": {"completed": NOW * 1000}, "tokens": {"input": 300, "output": 40, "reasoning": 10, "cache": {"read": 700, "write": 0}}})))
        db.commit()
        db.close()
        # The desktop app's folder and the command line tool's. One call is in both, as in a fork.
        app, cli = (home / ".gemini" / n / "conversations" for n in ("antigravity", "antigravity-cli"))
        conversation(app / "a1.db", [("g1", NOW - 5000, 100, 20, 900), ("g2", NOW - 4000, 200, 30, 800)])
        conversation(cli / "a2.db", [("g2", NOW - 4000, 200, 30, 800), ("g3", NOW - 3000, 300, 40, 700)])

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

    want = {"claude": (20, 40, 10, 200), "codex": (100, 0, 50, 900), "go": (300, 0, 50, 700), "agy": (600, 0, 90, 2400)}
    until(lambda: srv.totals() == want)
    check("tokens from the agents' files", srv.totals(), want)
    with open(log, "a") as f:
        f.write(last[40:])
    want["claude"] = (30, 60, 15, 300)
    until(lambda: srv.totals() == want, 15)
    check("a half-written line is read when it's whole", srv.totals(), want)
    check("tokens by project", sorted(srv.totals("project")), ["billing-api", "garden", "mobile-app", "storefront"])
    antigravity(srv, home, want)
    whole_history(srv, home, log, want)

    until(lambda: any(p["id"] == "codex" and p["limits"] for p in srv.ask("GET", "/v1/now")[1]["plans"]))
    plan = next(p for p in srv.ask("GET", "/v1/now")[1]["plans"] if p["id"] == "codex")
    check("Codex's limits", (plan["plan"], [(l["kind"], l["used"]) for l in plan["limits"]]), ("ChatGPT Plus", [("five_hour", 82.0), ("weekly", 27.0)]))

    plan = until(lambda: next((p for p in srv.ask("GET", "/v1/now")[1]["plans"] if p["id"] == "claude" and p["limits"]), None))
    check("Claude's limits, from Claude Code", (plan["plan"], plan["origin"], [(l["kind"], l["used"]) for l in plan["limits"]]), ("Pro", "asked", [("five_hour", 41.0), ("weekly", 63.0)]))
    folder_, plugins, leak, args = (home / "claude.log").read_text().splitlines()[0].split("|")
    check("Claude Code runs bare, in Headroom's folder", (pathlib.Path(folder_).resolve() == (folder / "agents").resolve(), plugins.startswith(str(folder)), leak, "--no-session-persistence" in args), (True, True, "", True))

    own = home / "own.sh"
    own.write_text("#!/bin/sh\ncat >/dev/null\necho mine\n")
    check("the status line runs your own", srv.cli("statusline", "--", "sh", str(own), stdin=claude), (0, "mine\n"))
    srv.cli("statusline", "--from", "antigravity", stdin=(ROOT / "fixtures/antigravity-status.json").read_bytes())
    plans = {p["id"]: p for p in srv.ask("GET", "/v1/now")[1]["plans"]}
    check("Claude's limits, from its status line", [l["used"] for l in plans["claude"]["limits"]], [12.0, 64.0])
    check("Antigravity's limits, turned into used", len(plans["agy"]["limits"]), 4)
    refresh(srv, home)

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
    data = b"".join(p.read_bytes() for p in folder.rglob("*") if p.is_file())
    check("no prompt text in the data", b"SECRET" in data, False)
    check("no address in the data", re.findall(rb"[\w.+-]+@[\w-]+\.\w+", data), [])
    check("the data file is sound", sqlite3.connect(folder / "headroom.db").execute("PRAGMA integrity_check").fetchone()[0], "ok")
    check("a command with no server says so", srv.cli("now")[0], 1)
    srv.start()
    check("everything is still there after a restart", srv.totals(), after)


def antigravity(srv, home, want):
    app = home / ".gemini/antigravity/conversations"
    source = lambda: next(s for s in srv.ask("GET", "/v1/sources")[1] if s["id"] == "agy")
    check("reading leaves nothing beside Antigravity's files", sorted(p.name for p in app.iterdir()), ["a1.db"])
    # Antigravity is open: its newest call is only in the -wal file.
    db = conversation(app / "a1.db", [("g4", NOW - 100, 1000, 1, 0)], wal=True)
    want["agy"] = (1600, 0, 91, 2400)
    until(lambda: srv.totals() == want, 15)
    check("a call that Antigravity hasn't folded in yet", srv.totals(), want)
    db.close()
    check("no trouble with files that can be read", source()["error"], "")
    (app / "old.pb").write_bytes(os.urandom(300))
    (app / "bad.db").write_bytes(b"not a database")
    strange = sqlite3.connect(app / "new.db")
    strange.execute("CREATE TABLE calls (id TEXT)")
    strange.commit()
    strange.close()
    until(lambda: source()["error"], 15)
    check("files that can't be read are told", (source()["error"].startswith("2 Antigravity conversations"), srv.totals() == want), (True, True))
    check("an encrypted one is told apart", source()["sealed"], 1)
    for n in ("old.pb", "bad.db", "new.db"):
        (app / n).unlink()
    until(lambda: not source()["error"], 15)
    check("and no longer once they're gone", source()["error"], "")
    tags = {s["id"]: (s["limits"], s["tokens"]) for s in srv.ask("GET", "/v1/sources")[1]}
    check("the labels say what was read", (tags["agy"], tags["go"], tags["codex"][1]), (("none", "local"), ("none", "local"), "local"))


def whole_history(srv, home, log, want):
    first = lambda: {s["id"]: s["first"] for s in srv.ask("GET", "/v1/sources")[1]}
    old = NOW - 200 * 86400
    replies = [(1000, 600, 50), (2000, 1500, 70)]
    kept = home / ".codex/archived_sessions"
    kept.mkdir()
    (kept / "a.jsonl.zst").write_bytes(zstd.compress("".join(old_codex_lines("t8", old, replies)).encode()))
    # A fork: its parent's two replies, written again later, and one of its own.
    fork = kept / "b.jsonl.zst"
    fork.write_bytes(zstd.compress("".join(old_codex_lines("t9", old + 86400, [*replies, (500, 0, 5)])).encode()))
    (kept / "c.jsonl.zst").write_bytes(zstd.compress(b"x" * 5000)[:-9])
    ancient = log.with_name("s0.jsonl")
    ancient.write_text(claude_line("req_0", NOW - 390 * 86400, out=7))
    for p in (*kept.iterdir(), ancient):
        os.utime(p, (old, old))
    all_ = {**want, "codex": (100 + 400 + 500 + 500, 0, 50 + 125, 900 + 2100), "claude": (40, 80, 22, 400)}
    until(lambda: srv.totals(every=True) == all_, 15)
    check("files of any age count, and a fork's copies count once", srv.totals(every=True), all_)
    check("the last 30 days stay as they were", srv.totals(), want)
    check("a copy has the time of the original", first()["codex"], old)
    code, u = srv.ask("GET", f"/v1/usage?from=0&to={NOW + 1}")
    check("all of it comes in weeks", (code, u["bucket"], 56 <= len(u["buckets"]) <= 58, u["from"] <= NOW - 390 * 86400), (200, "week", True, True))
    codex = lambda: next(s for s in srv.ask("GET", "/v1/sources")[1] if s["id"] == "codex")
    check("a damaged file is told", (codex()["error"], codex()["left"]), ("One Codex session file couldn't be read, so its tokens are missing.", 0))
    for p in (*kept.iterdir(), ancient):
        p.unlink()
    until(lambda: not codex()["error"], 15)
    check("tokens stay when their files are gone", (codex()["error"], srv.totals(every=True)), ("", all_))
    # Killed at once, not stopped: what is stored must still fit how far the reading got.
    srv.proc.kill()
    srv.proc.wait()
    srv.start()
    time.sleep(3)
    check("a kill neither loses nor doubles anything", srv.totals(every=True), all_)


def refresh(srv, home):
    now = lambda: srv.ask("GET", "/v1/now")[1]
    plans = lambda: {p["id"]: p for p in now()["plans"]}
    lines = lambda n: len((home / n).read_text().splitlines()) if (home / n).exists() else 0
    check("agy doesn't run by itself", lines("agy.log"), 0)
    asked = lines("claude.log")
    check("an agent's token can't refresh", srv.ask("POST", "/v1/refresh", token=srv.ingest)[0], 401)
    for _ in range(3):
        srv.ask("POST", "/v1/refresh")
    check("it says that it's asking", now()["asking"], True)
    until(lambda: not now()["asking"], 20)
    check("three presses at once ask once", (now()["asking"], lines("agy.log"), lines("claude.log") - asked), (False, 2, 1))
    p = plans()
    check("Antigravity's limits, from agy", (p["agy"]["origin"], sorted((l["pool"], l["kind"], l["used"]) for l in p["agy"]["limits"])), ("asked", [("gemini", "five_hour", 0.0), ("gemini", "weekly", 60.0)]))
    check("Claude's limits are fresh again", [l["used"] for l in p["claude"]["limits"]], [41.0, 63.0])
    (home / "claude.out").touch()
    srv.ask("POST", "/v1/refresh")
    until(lambda: not now()["asking"], 20)
    p = plans()
    check("one that fails keeps its numbers and says why", ([l["used"] for l in p["claude"]["limits"]], p["claude"]["error"]), ([41.0, 63.0], "Claude Code gave no limits this time"))
    check("and doesn't hide the others", (p["codex"]["error"], len(p["codex"]["limits"])), ("", 2))
    check("agy runs once a minute at most", lines("agy.log"), 2)


sys.exit(main())
