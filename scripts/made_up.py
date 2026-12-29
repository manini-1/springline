"""A made-up home folder with made-up agents, and a server of its own to read it.

Used by check-live.py and check-faults.py. Nothing here touches your own agents, settings or
Keychain: HOME, PATH and the data folder all point into a temporary folder, and `codex`, `claude`
and `agy` are small scripts that answer like the real ones.
"""
import datetime, json, pathlib, signal, socket, sqlite3, subprocess, sys, time, urllib.error, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
BINARY = str(pathlib.Path(sys.argv[1]).resolve())
NOW = int(time.time())
failures = []


def check(name, got, want):
    ok = got == want
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f"\n      got  {got!r}\n      want {want!r}"))
    if not ok:
        failures.append(name)


def result():
    print(f"\n{len(failures)} failed" if failures else "\nall passed")
    return 1 if failures else 0


def iso(t):
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")


def claude_line(
    rid, t, fresh=10, write=20, out=5, read=100, cwd="/Users/ada/work/storefront", model="claude-opus-5-6",
):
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
        use = lambda n: {
            "input_tokens": n[0], "cached_input_tokens": n[1], "output_tokens": n[2],
            "total_tokens": n[0] + n[2],
        }
        line = json.dumps({"timestamp": iso(t + i), "type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": use(total), "last_token_usage": use(r)}}}) + "\n"
        yield line + line


# Each of the three notes whether it was given the setting that is only meant for the server.
FAKE_CODEX = f"""#!/bin/sh
echo "codex ${{MallocSpaceEfficient-without}}" >> "$HOME/setting.log"
echo "$PWD|$LEAK|$*" >> "$HOME/codex.log"
while read -r line; do case "$line" in *rateLimits/read*) echo '{json.dumps({"id": 2, "result": {"rateLimits": {
    "limitId": "codex", "planType": "plus",
    "primary": {"usedPercent": 82, "windowDurationMins": 300, "resetsAt": NOW + 9600},
    "secondary": {"usedPercent": 27, "windowDurationMins": 10080, "resetsAt": NOW + 400000}}}})}' ;; esac; done
"""


# Claude Code answers with 41% and 63%. It notes how it was started, and `claude.out` breaks it.
FAKE_CLAUDE = f"""#!/bin/sh
echo "claude ${{MallocSpaceEfficient-without}}" >> "$HOME/setting.log"
echo "$PWD|$CLAUDE_CODE_PLUGIN_CACHE_DIR|$CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC|$LEAK|$*" >> "$HOME/claude.log"
while read -r line; do case "$line" in *get_usage*)
  if [ -e "$HOME/claude.out" ]; then echo '{json.dumps({"type": "control_response", "response": {"subtype": "success", "request_id": "2", "response": {"rate_limits": None}}})}'
  else echo '{json.dumps({"type": "control_response", "response": {"subtype": "success", "request_id": "2", "response": {"subscription_type": "pro", "rate_limits": {
    "five_hour": {"utilization": 41, "resets_at": iso(NOW + 9600)}, "seven_day": {"utilization": 63, "resets_at": iso(NOW + 400000)}}}}})}'; fi ;; esac; done
"""

FAKE_AGY = f"""#!/bin/sh
echo "agy ${{MallocSpaceEfficient-without}}" >> "$HOME/setting.log"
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


def opencode(home, replies, wal=False):
    """OpenCode's database, with one finished reply for each (id, time, tokens). `None` is a reply that broke off.
    With `wal` it stays open, and the replies are only in the file beside it."""
    (home / ".local/share/opencode").mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(home / ".local/share/opencode/opencode.db")
    db.execute("PRAGMA journal_mode = WAL")
    db.execute("CREATE TABLE IF NOT EXISTS session_v2 (id TEXT PRIMARY KEY, directory TEXT, project_id TEXT)")
    db.execute("CREATE TABLE IF NOT EXISTS project (id TEXT PRIMARY KEY, worktree TEXT)")
    db.execute("CREATE TABLE IF NOT EXISTS session_message (id TEXT PRIMARY KEY, session_id TEXT, type TEXT, time_created INTEGER, data TEXT)")
    db.execute("INSERT OR IGNORE INTO session_v2 VALUES ('o1', '/Users/ada/work/billing-api', NULL)")
    for rid, t, tokens in replies:
        data = {"model": {"id": "kimi-k3"}, "time": {"completed": NOW * 1000}}
        data |= {"error": {"name": "Aborted"}} if tokens is None else {"finish": "stop", "tokens": tokens}
        db.execute(
            "INSERT INTO session_message VALUES (?,'o1','assistant',?,?)",
            (rid, t * 1000, json.dumps(data)),
        )
    db.commit()
    if wal:
        return db
    db.close()


def conversation(path, calls, wal=False):
    """Antigravity's file for one conversation: each call is in both of its tables."""
    path.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(path)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE IF NOT EXISTS trajectory_metadata_blob (id TEXT PRIMARY KEY, data BLOB)")
    db.execute("CREATE TABLE IF NOT EXISTS gen_metadata (idx INTEGER PRIMARY KEY, data BLOB)")
    db.execute("CREATE TABLE IF NOT EXISTS steps (idx INTEGER PRIMARY KEY, metadata BLOB, step_payload BLOB)")
    db.execute(
        "INSERT OR IGNORE INTO trajectory_metadata_blob VALUES ('main', ?)",
        (msg(1, msg(1, "file:///Users/ada/work/garden")),),
    )
    for rid, t, fresh, out, read in calls:
        db.execute(
            "INSERT INTO gen_metadata (data) VALUES (?)",
            (
                msg(
                    1, msg(1, "SECRET PROMPT TEXT"), counts(4, rid, fresh, out, read),
                    msg(19, "gemini-neon"),
                ),
            ),
        )
        db.execute(
            "INSERT INTO steps (metadata, step_payload) VALUES (?, 'SECRET PROMPT TEXT')",
            (
                msg(1, num(1, t)) + msg(
                    4, "SECRET TOOL CALL ada@example.com",
                ) + counts(9, rid, fresh, out, read),
            ),
        )
    db.commit()
    if wal:
        return db
    db.close()


def devin(home, replies, wal=False):
    """Devin's database, with one reply for each (request, time, input, output, cache read). A cache count of `None` is
    left out, as Devin does. Like the real one it holds a request more than once, and rows that are no replies."""
    (home / ".local/share/devin/cli").mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(home / ".local/share/devin/cli/sessions.db")
    db.execute("PRAGMA journal_mode = WAL")
    db.execute("CREATE TABLE IF NOT EXISTS sessions (id TEXT PRIMARY KEY, working_directory TEXT)")
    db.execute("CREATE TABLE IF NOT EXISTS message_nodes (row_id INTEGER PRIMARY KEY AUTOINCREMENT, session_id TEXT, chat_message TEXT, created_at INTEGER)")
    db.execute("INSERT OR IGNORE INTO sessions VALUES ('quiet-harbor', '/Users/ada/work/lighthouse')")
    add = lambda t, message: db.execute("INSERT INTO message_nodes (session_id, chat_message, created_at) VALUES ('quiet-harbor',?,?)", (json.dumps(message), t))
    for rid, t, fresh, out, read in replies:
        add(t, {"role": "user", "content": "SECRET PROMPT TEXT", "metadata": {"metrics": None}})
        reply = {"role": "assistant", "content": "SECRET PROMPT TEXT", "metadata": {
            "request_id": rid, "created_at": iso(t), "generation_model": "swe-9", "finish_reason": "stop",
            "metrics": {"input_tokens": fresh, "output_tokens": out, "cache_read_tokens": read, "cache_creation_tokens": None}}}
        add(t, reply)
        add(t + 1, reply)
    # One that broke off before there was anything to count.
    add(NOW, {"role": "assistant", "metadata": {"request_id": "x", "created_at": iso(NOW), "finish_reason": None, "metrics": {"input_tokens": None, "output_tokens": 0}}})
    db.commit()
    if wal:
        return db
    db.close()


def zcode(home, replies, older=(), wal=False):
    """ZCode's database, with one request for each (reply, time, input with its cache, output, cache read, cache write).
    `older` are replies from before it kept its table of requests, as (id, time, input, output, cache read)."""
    (home / ".zcode/cli/db").mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(home / ".zcode/cli/db/db.sqlite")
    db.execute("PRAGMA journal_mode = WAL")
    db.execute("CREATE TABLE IF NOT EXISTS session (id TEXT PRIMARY KEY, directory TEXT)")
    db.execute("CREATE TABLE IF NOT EXISTS message (id TEXT PRIMARY KEY, session_id TEXT, time_created INTEGER, data TEXT)")
    counts = ("input_tokens", "output_tokens", "reasoning_tokens", "cache_read_input_tokens", "cache_creation_input_tokens")
    db.execute(f"CREATE TABLE IF NOT EXISTS model_usage (id TEXT PRIMARY KEY, session_id TEXT, assistant_message_id TEXT, model_id TEXT, status TEXT, started_at INTEGER, completed_at INTEGER, {' INTEGER, '.join(counts)} INTEGER)")
    db.execute("INSERT OR IGNORE INTO session VALUES ('sess_1', '/Users/ada/work/observatory')")

    def message(rid, t, whole, out, read, write=0):
        data = {"role": "assistant", "modelID": "glm-6", "time": {"created": t * 1000, "completed": t * 1000 + 9}, "tokens": {
            "input": whole, "output": out, "reasoning": 0, "cache": {"read": read, "write": write}}}
        db.execute("INSERT INTO message VALUES (?,'sess_1',?,?)", (rid, t * 1000, json.dumps(data)))

    for rid, t, whole, out, read, write, *status in replies:
        message(rid, t, whole, out, read, write)
        db.execute(
            "INSERT INTO model_usage VALUES (?,'sess_1',?,'glm-6',?,?,?,?,?,1,?,?)",
            ("u-" + rid, rid, *(status or ["completed"]), t * 1000, None if status == ["running"] else t * 1000 + 9, whole, out, read, write),
        )
    # A request that broke off, and one of ZCode's own, which no message belongs to.
    db.execute("INSERT OR IGNORE INTO model_usage VALUES ('u-x','sess_1',NULL,'glm-6','error',?,?,NULL,NULL,NULL,NULL,NULL)", (NOW * 1000, NOW * 1000))
    db.execute("INSERT OR IGNORE INTO model_usage VALUES ('u-title','sess_1',NULL,'glm-6','completed',?,?,600,0,0,600,0)", ((NOW - 400) * 1000, (NOW - 398) * 1000))
    for reply in older:
        message(*reply)
    db.commit()
    if wal:
        return db
    db.close()


class Server:
    def __init__(self, home, port):
        self.home, self.port = home, port
        self.env = {
            "HOME": str(home), "PATH": f"{home}/bin:/usr/bin:/bin", "SPRINGLINE_PORT": str(port), "TZ": "UTC",
            "USER": "ada", "TMPDIR": str(home), "LEAK": "leaked",
            "MallocSpaceEfficient": "1",  # as the app starts it
        }
        self.start()

    def start(self):
        self.proc = subprocess.Popen([BINARY, "serve"], env=self.env, stderr=subprocess.PIPE)
        self.proc.stderr.readline()
        self.client = (self.home / ".springline/client-token").read_text()
        self.ingest = (self.home / ".springline/ingest-token").read_text()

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
            return e.code, json.loads(e.read() or b"null")

    def cli(self, *args, stdin=b""):
        r = subprocess.run([BINARY, *args], env=self.env, input=stdin, capture_output=True, timeout=15)
        return r.returncode, r.stdout.decode()

    def count_by_itself(self, on=True):
        """New tokens are looked for every ten seconds. Without this only at the start and on request."""
        self.ask("PUT", "/v1/settings", {**self.ask("GET", "/v1/settings")[1], "counts_by_itself": on})

    def totals(self, by="agent", every=False):
        days = "from=0" if every else f"from={NOW - 86400 * 30}&bucket=day"
        _, u = self.ask("GET", f"/v1/usage?{days}&to={NOW + 3600}&by={by}")
        counts = ("fresh", "cache_write", "output", "cache_read")
        return {g["key"]: tuple(g["sum"][k] for k in counts) for g in u["groups"]}


def until(what, seconds=12):
    end = time.time() + seconds
    while time.time() < end:
        got = what()
        if got:
            return got
        time.sleep(0.1)
    return what()


def install_agents(home):
    (home / "bin").mkdir()
    for name, text in (("codex", FAKE_CODEX), ("claude", FAKE_CLAUDE), ("agy", FAKE_AGY)):
        (home / "bin" / name).write_text(text)
        (home / "bin" / name).chmod(0o755)


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]
