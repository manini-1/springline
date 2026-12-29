#!/usr/bin/env python3
"""Runs the built server against a made-up home folder and checks what it answers.

    scripts/check-live.py path/to/springline
"""
import json, os, pathlib, random, re, shutil, socket, sqlite3, subprocess, sys, tempfile, threading, time, traceback

try:
    from compression import zstd
except ImportError:
    sys.exit("check-live.py needs Python 3.14 or newer, for its Zstandard packer")

from footprint import megabytes
from made_up import *

AGENTS = ("claude", "codex", "go", "agy", "devin", "zcode")


def beside(work):
    """Runs a part of the checks beside the rest. One that breaks off has failed: a thread tells nobody."""
    def run_it():
        try:
            work()
        except BaseException:
            traceback.print_exc()
            check(f"{work.__name__} came to its end", False, True)

    thread = threading.Thread(target=run_it)
    thread.start()
    return thread


def main():
    # The first takes more than a minute.
    others = [beside(work) for work in (as_after_a_recount, on_request, a_long_history, a_slow_agent, rounds, ending_in_a_round, absurd_questions)]
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        logs = home / ".claude/projects/-Users-ada-work-storefront"
        logs.mkdir(parents=True)
        log = logs / "s1.jsonl"
        last = claude_line("req_3", NOW - 60)
        # The first reply is written twice as it grows, and the last line is only half there.
        log.write_text(claude_line("req_1", NOW - 7200, out=1) + claude_line("req_1", NOW - 7200) + "not json\n" + claude_line("req_2", NOW - 3600) + last[:40])
        # Whoever opens a pipe waits until someone writes to it, which here is never.
        os.mkfifo(logs / "pipe.jsonl")
        codex = home / ".codex/sessions/2026/12/24"
        codex.mkdir(parents=True)
        (codex / "rollout.jsonl").write_text("".join(codex_lines(NOW - 1800)))
        install_agents(home)
        opencode(
            home,
            [("m1", NOW - 900, {"input": 300, "output": 40, "reasoning": 10, "cache": {"read": 700, "write": 0}})],
        )
        devin(home, [("d1", NOW - 90_000, 70, 8, 500), ("d2", NOW - 600, 30, 2, None)])
        zcode(home, [("z1", NOW - 500, 530, 40, 400, 30)], older=[("z0", NOW - 80 * 86_400, 9, 1, 9), ("z2", NOW - 10 * 86_400, 77, 20, 50)])
        # The desktop app's folder and the command line tool's. One call is in both, as in a fork.
        app, cli = (home / ".gemini" / n / "conversations" for n in ("antigravity", "antigravity-cli"))
        conversation(app / "a1.db", [("g1", NOW - 5000, 100, 20, 900), ("g2", NOW - 4000, 200, 30, 800)])
        os.mkfifo(app / "pipe.db")
        conversation(cli / "a2.db", [("g2", NOW - 4000, 200, 30, 800), ("g3", NOW - 3000, 300, 40, 700)])

        srv = Server(home, free_port())
        try:
            run(srv, home, log, last)
        finally:
            srv.proc.kill()
            srv.proc.wait()
            # An agent that the server had just started still writes into the folder for a moment.
            until(lambda: subprocess.run(["pgrep", "-f", d], capture_output=True).returncode != 0, 10)
    for other in others:
        other.join()
    return result()


def devins_database(srv, home, want):
    """Devin's own database: only new rows are read, a reply that grows is read again, and nothing is left beside it."""
    folder = home / ".local/share/devin/cli"
    check("nothing is left beside Devin's database", [p.name for p in folder.iterdir()], ["sessions.db"])
    db = devin(home, [("d3", NOW - 60, 5, 1, 40)], wal=True)
    want["devin"] = (105, 0, 11, 540)
    until(lambda: srv.totals() == want, 15)
    check("a new reply in Devin's database, while Devin has it open", srv.totals(), want)
    db.execute("""UPDATE message_nodes SET chat_message = json_set(chat_message, '$.metadata.metrics.output_tokens', 9)
                  WHERE json_extract(chat_message, '$.metadata.request_id') = 'd3'""")
    db.commit()
    want["devin"] = (105, 0, 19, 540)
    until(lambda: srv.totals() == want, 15)
    check("a reply that Devin finishes later", srv.totals(), want)
    db.execute("""INSERT INTO message_nodes (session_id, chat_message, created_at)
                  SELECT session_id, json_remove(chat_message, '$.metadata.metrics.input_tokens'), created_at
                  FROM message_nodes WHERE json_extract(chat_message, '$.metadata.request_id') = 'd3' LIMIT 1""")
    db.commit()
    error = lambda: next(s["error"] for s in srv.ask("GET", "/v1/sources")[1] if s["id"] == "devin")
    until(error, 15)
    check("one that can't be read is told", error(), "One Devin reply couldn't be read, so its tokens are missing.")
    db.execute("DELETE FROM message_nodes WHERE json_type(chat_message, '$.metadata.metrics.output_tokens') = 'integer' AND json_type(chat_message, '$.metadata.metrics.input_tokens') IS NULL")
    db.commit()
    until(lambda: not error(), 15)
    check("until it's gone", (error(), srv.totals()), ("", want))
    db.close()


def zcodes_database(srv, home, want):
    """ZCode's own database: the same reply never counts twice, whichever of its two tables names it."""
    folder = home / ".zcode/cli/db"
    check("nothing is left beside ZCode's database", [p.name for p in folder.iterdir()], ["db.sqlite"])
    db = zcode(home, [("z3", NOW - 40, 10, 2, 4, 1), ("z4", NOW - 30, 99, 9, 0, 0, "running")], wal=True)
    want["zcode"] = (132, 31, 62, 1054)
    until(lambda: srv.totals() == want, 15)
    check("a new reply in ZCode's database, without the one that isn't finished", srv.totals(), want)
    db.execute("UPDATE model_usage SET status = 'completed', completed_at = ? WHERE id = 'u-z4'", (NOW * 1000,))
    db.commit()
    want["zcode"] = (231, 31, 71, 1054)
    until(lambda: srv.totals() == want, 15)
    check("and that one once it is", srv.totals(), want)
    db.close()


def absurd_questions():
    """No question ends the server, and none is told to a server that the asker didn't mean."""
    with tempfile.TemporaryDirectory() as d:
        srv = Server(pathlib.Path(d), free_port())
        try:
            most = 2**63
            for days in (f"to={-most}", f"from=0&to={-most}", f"from={-most}&to={most - 1}", f"from=0&to={1 - most}&bucket=month", f"from={most - 1}"):
                check(f"usage with {days}", srv.ask("GET", f"/v1/usage?{days}")[0] in (200, 400), True)
            check("the server is still there", srv.ask("GET", "/v1/now")[0], 200)
            for port in ("65536", "-1", "4 777", "x"):
                r = subprocess.run([BINARY, "serve"], env={**srv.env, "SPRINGLINE_PORT": port}, capture_output=True, timeout=5)
                check(f"a server with the port {port!r} doesn't start", (r.returncode, b"port 1" in r.stderr), (1, True))
        finally:
            srv.stop()


def rounds():
    """All agents are asked at the same time, one that hangs keeps nobody waiting, and a new choice holds at once."""
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        install_agents(home)
        (home / "bin/claude").write_text(f'#!/bin/sh\necho x >> "{home}/claude.log"\nwhile read -r line; do :; done\n')
        srv = Server(home, free_port())
        now = lambda: srv.ask("GET", "/v1/now")[1]
        plans = lambda: {p["id"]: p for p in now()["plans"]}
        runs = lambda n: len(p.read_text().splitlines()) if (p := home / f"{n}.log").exists() else 0
        choose = lambda n: srv.ask("PUT", "/v1/settings", {**srv.ask("GET", "/v1/settings")[1], "check_every": n})[0]
        try:
            check("every five minutes at first", srv.ask("GET", "/v1/settings")[1]["check_every"], 5)
            check("no other number of minutes", (choose(1), choose(-5), choose(2)), (400, 400, 200))
            srv.ask("POST", "/v1/begin", {"agents": ["claude", "codex", "agy"], "history": False})
            began = time.time()
            answered = lambda: [i for i, p in sorted(plans().items()) if p["limits"]] == ["agy", "codex"]
            check("one that hangs keeps no other answer back", until(answered, 8), True)
            told = plans()
            check("they are asked at the same time", len({p["asked_at"] or p["asking_since"] for p in told.values()}), 1)
            check("and it is still being asked", (bool(told["claude"]["asking_since"]), told["codex"]["asking_since"]), (True, None))
            check("a choice in the middle of a round", choose(2), 200)
            check("one that never answers is given up on", until(lambda: plans()["claude"]["error"], 32), "Claude Code didn't answer in time")
            told = now()
            plan = {p["id"]: p for p in told["plans"]}
            check("the next round is two minutes after this one began", told["next_at"] - told["round_at"], 120)
            check("whoever was silent sits it out", plan["claude"]["next_at"] - plan["codex"]["next_at"], 120)
            check("and nobody is asked before", (runs("claude"), runs("codex"), runs("agy")), (1, 1, 2))
            until(lambda: runs("codex") > 1, 130 - (time.time() - began))
            check("two minutes later they are asked again", 119 <= time.time() - began < 128, True)
            until(lambda: now()["round_at"] > told["round_at"], 10)
            check("without the silent one", (runs("claude"), runs("codex"), runs("agy")), (1, 2, 4))
            choose(0)
            check("with only Refresh there is no next time", (now()["next_at"], plans()["codex"]["next_at"]), (None, None))
            srv.stop()
            srv.start()
            time.sleep(7)
            check("and a start of the server asks nobody", (runs("claude"), runs("codex"), runs("agy")), (1, 2, 4))
            choose(5)
            check("until there is a time again", until(lambda: runs("codex") == 3, 8), True)
        finally:
            srv.stop()


def ending_in_a_round():
    """When Springline quits while it asks, every program that it started ends with it, and leaves nothing behind."""
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        install_agents(home)
        # They read nothing, or start a program of their own.
        for name, waits in (("claude", "exec /bin/sleep 20"), ("codex", "exec /bin/sleep 20"), ("agy", "/bin/sleep 20\necho late")):
            (home / f"bin/{name}").write_text(f'#!/bin/sh\n[ "$1" = --version ] && {{ echo 1.6.4; exit; }}\necho $$ >> {home}/{name}.pid\n{waits}\n')
        srv = Server(home, free_port())
        try:
            srv.ask("POST", "/v1/begin", {"agents": ["claude", "codex", "agy"], "history": False})
            pids = lambda: [int(p.read_text()) for p in home.glob("*.pid") if p.read_text().strip()]
            check("all three are being asked", until(lambda: len(pids()) == 3, 10), True)
            groups = pids()
            there = subprocess.run(["ps", "-axo", "pid=,ppid="], capture_output=True, text=True).stdout.split("\n")
            mine = {str(p) for p in groups}
            mine |= {pid for pid, parent in (line.split() for line in there if line) if parent in mine}
            check("and one has started another program", len(mine), 4)
            began = time.time()
            srv.ask("POST", "/v1/stop")
            check("the server ends all the same", srv.proc.wait(20), 0)
            check("within a second", time.time() - began < 1, True)
            alive = lambda: subprocess.run(["ps", "-o", "pid=", "-p", ",".join(mine)], capture_output=True, text=True).stdout.split()
            check("and nothing that it started goes on", (until(lambda: not alive(), 2), alive()), (True, []))
            check("no file is left where they worked", [p.name for p in (home / ".springline/agents").glob("*")], [])
        finally:
            srv.proc.kill()
            srv.proc.wait()
            subprocess.run(["pkill", "-f", d])


def a_slow_agent():
    """An agent that takes its time doesn't keep the server from ending."""
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        install_agents(home)
        asked = home / "asked"
        (home / "bin/claude").write_text(f"#!/bin/sh\ntouch {asked}\nexec /bin/sleep 15\n")
        srv = Server(home, free_port())
        try:
            srv.ask("PATCH", "/v1/sources/claude", {"enabled": True})
            check("a slow agent is asked", until(asked.exists), True)
            began = time.time()
            srv.ask("POST", "/v1/stop")
            check("the server ends all the same", srv.proc.wait(20), 0)
            check("within a second", time.time() - began < 1, True)
        finally:
            srv.proc.kill()
            srv.proc.wait()
            subprocess.run(["pkill", "-f", d])


def a_long_history():
    """However long the history is, the server keeps little of it in memory."""
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        for i in range(30):
            p = home / f".claude/projects/p{i}/s.jsonl"
            p.parent.mkdir(parents=True)
            p.write_text("".join(claude_line(f"r{i}-{k}", NOW - 30 * 86400 + k * 1000 + i) for k in range(2000)))
        install_agents(home)
        srv = Server(home, free_port())
        try:
            srv.ask("PATCH", "/v1/sources/claude", {"enabled": True})
            # Each of them has ten new tokens.
            replies = lambda: srv.totals(every=True).get("claude", (0,))[0] // 10
            until(lambda: replies() == 60_000, 40)
            check("a history of 60,000 replies is counted", replies(), 60_000)
            held = megabytes(srv.proc.pid)
            check("and the server holds less than 9 MB after it", held if held >= 9 else "less", "less")
        finally:
            srv.stop()


def on_request():
    """Without counting by itself, the agents' files stay untouched until someone wishes it."""
    with tempfile.TemporaryDirectory() as d:
        home = pathlib.Path(d)
        log = home / ".claude/projects/p/s.jsonl"
        codex = home / ".codex/sessions/2026/12/24/a.jsonl"
        chats = home / ".gemini/antigravity/conversations"
        for p in (log, codex):
            p.parent.mkdir(parents=True)
        whole = {"input": 300, "output": 40, "reasoning": 10, "cache": {"read": 700, "write": 0}}
        log.write_text(claude_line("r1", NOW - 900))
        codex.write_text("".join(codex_lines(NOW - 800)))
        opencode(home, [("m1", NOW - 700, whole)])
        conversation(chats / "a1.db", [("g1", NOW - 600, 100, 20, 900)])
        install_agents(home)
        srv = Server(home, free_port())
        now = lambda: srv.ask("GET", "/v1/now")[1]
        fresh = lambda s=srv: {i: t[0] for i, t in s.totals(every=True).items()}
        runs = lambda: [len(p.read_text().splitlines()) if (p := home / f"{n}.log").exists() else 0 for n in ("agy", "claude")]
        done = lambda: until(lambda: not now()["counting"], 20)

        def more(n):
            with log.open("a") as f:
                f.write(claude_line(f"r{n}", NOW - n))
            codex.with_name(f"b{n}.jsonl").write_text("".join(codex_lines(NOW - 100 - n)).replace('"t1"', f'"t{n}"'))
            opencode(home, [(f"m{n}", NOW - n, whole)])
            conversation(chats / f"a{n}.db", [(f"g{n}", NOW - n, 100, 20, 900)])

        try:
            for i in ("claude", "codex", "go", "agy"):
                srv.ask("PATCH", f"/v1/sources/{i}", {"enabled": True})
            one = {"claude": 10, "codex": 100, "go": 300, "agy": 100}
            until(lambda: fresh() == one and not now()["counting"])
            check("a source that is switched on is read at once", fresh(), one)

            time.sleep(1)
            more(2)
            files = [p for p in (log, codex, *chats.iterdir()) if p.is_file()]
            # A time long ago, so that macOS writes down the next time that someone reads the file.
            for p in files:
                os.utime(p, (NOW - 9 * 86400, p.stat().st_mtime))
            touched = lambda: [p.name for p in files if p.stat().st_atime > NOW - 86400]
            before = now()["counted_at"]
            time.sleep(35)
            check("then no file is read by itself", (fresh(), touched(), now()["counted_at"]), (one, [], before))
            asked = runs()
            check("an agent's token can't count", srv.ask("POST", "/v1/refresh/tokens", token=srv.ingest)[0], 401)
            for _ in range(3):
                srv.ask("POST", "/v1/refresh/tokens")
            done()
            two = {i: n * 2 for i, n in one.items()}
            check("a wish finds what is new in all four", (fresh(), now()["counted_at"] > before), (two, True))
            check("and reads the files, as this test can tell", log.name in touched(), True)
            check("but asks no agent for its limits", (runs(), now()["asking"]), (asked, False))

            log.chmod(0)
            broken = chats / "bad.db"
            broken.write_bytes(b"not a database")
            srv.ask("POST", "/v1/refresh/tokens")
            done()
            told = {s["id"]: s["token_error"] for s in srv.ask("GET", "/v1/sources")[1]}
            check(
                "what can't be read is told, and the wish ends", (told["agy"][:26], told["codex"], now()["counting"]),
                ("One Antigravity conversati", "", False),
            )
            log.chmod(0o600)
            broken.unlink()

            more(3)
            srv.count_by_itself()
            three = {i: n * 3 for i, n in one.items()}
            until(lambda: fresh() == three, 5)
            check("switching it on counts at once", fresh(), three)
            more(4)
            four = {i: n * 4 for i, n in one.items()}
            until(lambda: fresh() == four, 15)
            check("and goes on", fresh(), four)
            srv.count_by_itself(False)
            time.sleep(1)
            more(5)
            time.sleep(13)
            check("switching it off ends it", fresh(), four)
            srv.stop()
            srv.start()
            until(lambda: now()["counted_at"])
            five = {i: n * 5 for i, n in one.items()}
            until(lambda: fresh() == five, 5)
            check("Springline's start counts once", fresh(), five)
        finally:
            srv.proc.kill()
            srv.proc.wait()
            until(lambda: subprocess.run(["pgrep", "-f", d], capture_output=True).returncode != 0, 10)


def as_after_a_recount():
    """Only recent files are looked at every ten seconds. Whatever happens to the files, a server that reads them all
    from the start must come to the same totals."""
    dice, replies = random.Random(7), 0

    def reply(path, how="a"):
        nonlocal replies
        replies += 1
        with path.open(how) as f:
            f.write(claude_line(f"r{replies}", NOW - replies))

    def age(path, days):
        os.utime(path, (NOW - days * 86400,) * 2)

    with tempfile.TemporaryDirectory() as one, tempfile.TemporaryDirectory() as two:
        home, again = pathlib.Path(one), pathlib.Path(two) / "home"
        install_agents(home)
        projects = home / ".claude/projects"
        old = []
        for i in range(40):
            path = projects / f"-Users-ada-p{i % 4}/s{i}.jsonl"
            path.parent.mkdir(parents=True, exist_ok=True)
            reply(path)
            age(path, 3 + i)
            old.append(path)
        used = projects / "-Users-ada-p0/used.jsonl"
        reply(used)
        srv = Server(home, free_port())
        srv.count_by_itself()
        srv.ask("PATCH", "/v1/sources/claude", {"enabled": True})
        total = lambda s=srv: s.totals(every=True).get("claude", (0,))[0] // 10
        try:
            until(lambda: total() == replies)
            check("files of any age are read at the start", total(), replies)

            fresh = projects / "-Users-ada-new/deeper"
            fresh.mkdir(parents=True)
            reply(fresh / "s.jsonl")
            reply(used)
            until(lambda: total() == replies, 13)
            check("a new session in a new folder is there within ten seconds", total(), replies)

            start = time.time()
            reply(old[5])
            until(lambda: total() == replies, 63)
            took = time.time() - start
            check("an old session that goes on is there within a minute", (total(), took < 62), (replies, True))
            reply(old[5])
            until(lambda: total() == replies, 13)
            check("and within ten seconds from then on", total(), replies)

            reply(old[6])
            srv.ask("POST", "/v1/refresh")
            until(lambda: total() == replies, 5)
            check("Refresh looks at the old ones at once", total(), replies)

            for i in range(30):
                path = dice.choice([*old, used])
                match dice.randrange(5):
                    case 0 | 1:
                        reply(path)
                    case 2:
                        reply(path)
                        age(path, dice.choice([-400, 0, 2, 90]))
                    case 3:
                        reply(path.with_name(f"n{i}.jsonl"))
                        age(path.with_name(f"n{i}.jsonl"), dice.choice([0, 50]))
                    case 4:
                        # It has all its replies and one more, but is another file.
                        text = path.read_text()
                        reply(path.with_name("half"), "w")
                        path.with_name("half").write_text(text + path.with_name("half").read_text())
                        path.with_name("half").rename(path)
                time.sleep(0.4)
            until(lambda: total() == replies, 75)
            check("nothing is missed when files grow, come and are replaced", total(), replies)
            shutil.copytree(home, again, ignore=shutil.ignore_patterns(".springline"))
        finally:
            srv.proc.kill()
            srv.proc.wait()
        recount = Server(again, free_port())
        try:
            recount.ask("PATCH", "/v1/sources/claude", {"enabled": True})
            until(lambda: total(recount) == replies)
            check("a full recount comes to the same", total(recount), replies)
        finally:
            recount.proc.kill()
            recount.proc.wait()
            time.sleep(1)


def run(srv, home, log, last):
    folder = home / ".springline"
    check("the data folder is private", oct(folder.stat().st_mode & 0o777), "0o700")
    check("the token file is private", oct((folder / "client-token").stat().st_mode & 0o777), "0o600")

    check("no token, no answer", srv.ask("GET", "/v1/now", token="")[0], 401)
    check("an agent's token can't read", srv.ask("GET", "/v1/now", token=srv.ingest)[0], 401)
    check(
        "an agent's token can't change sources",
        srv.ask("PATCH", "/v1/sources/claude", {"enabled": True}, token=srv.ingest)[0], 401,
    )
    check("an unknown source", srv.ask("PATCH", "/v1/sources/grok", {"enabled": True})[0], 404)
    check("a change that changes nothing", srv.ask("PATCH", "/v1/sources/claude", {"on": True})[0], 400)

    code, now = srv.ask("GET", "/v1/now")
    check("nothing is set up on first launch", (code, now["setup"], now["plans"]), (200, False, []))
    sources = srv.ask("GET", "/v1/sources")[1]
    check(
        "every agent is found", [(s["id"], s["found"], s["enabled"]) for s in sources],
        [(i, True, False) for i in AGENTS],
    )

    check("tokens aren't counted by themselves at first", srv.ask("GET", "/v1/settings")[1]["counts_by_itself"], False)
    srv.count_by_itself()
    claude = (ROOT / "fixtures/claude-status.json").read_bytes()
    check(
        "a source that is off keeps nothing",
        (srv.ask("POST", "/v1/statusline", claude, srv.ingest)[0], srv.ask("GET", "/v1/now")[1]["plans"]),
        (204, []),
    )

    check(
        "a status line of an agent that has none is nobody else's",
        [srv.ask("POST", f"/v1/statusline?from={i}", claude, srv.ingest)[0] for i in ("codex", "grok")], [404, 404],
    )

    stream = socket.create_connection(("127.0.0.1", srv.port))
    stream.sendall(f"GET /v1/stream HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer {srv.client}\r\n\r\n".encode())
    stream.settimeout(5)
    check("the stream opens", b"text/event-stream" in stream.recv(4096), True)

    for i in AGENTS:
        srv.ask("PATCH", f"/v1/sources/{i}", {"enabled": True})
    check("the stream tells of a change", b"event: changed" in stream.recv(4096), True)

    want = {
        "claude": (20, 40, 10, 200), "codex": (100, 0, 50, 900), "go": (300, 0, 50, 700),
        "agy": (600, 0, 90, 2400), "devin": (100, 0, 10, 500),
        "zcode": (127, 30, 60, 1050),
    }
    check("no agent is without made-up files here", [s["id"] for s in sources if s["id"] not in want], [])
    until(lambda: srv.totals() == want)
    check("tokens from the agents' files", srv.totals(), want)
    # From here on only this test asks, see `rounds` for the rest. So everyone has to have been asked before that.
    answered = lambda: {p["id"] for p in srv.ask("GET", "/v1/now")[1]["plans"] if p["limits"]}
    check("everyone is asked once they are on", until(lambda: {"claude", "codex", "agy"} <= answered(), 30), True)
    settings = {**srv.ask("GET", "/v1/settings")[1], "check_every": 0}
    check("only Refresh asks from now on", srv.ask("PUT", "/v1/settings", settings)[0], 200)
    with open(log, "a") as f:
        f.write(last[40:])
    want["claude"] = (30, 60, 15, 300)
    until(lambda: srv.totals() == want, 15)
    check("a half-written line is read when it's whole", srv.totals(), want)
    more = {"input": 1, "output": 1, "reasoning": 0, "cache": {"read": 0, "write": 0}}
    opencode(home, [("m2", NOW - 800, more)])
    want["go"] = (301, 0, 51, 700)
    until(lambda: srv.totals() == want, 15)
    check("a new reply in OpenCode's database", srv.totals(), want)
    db = opencode(home, [("m3", NOW - 700, more)], wal=True)
    want["go"] = (302, 0, 52, 700)
    until(lambda: srv.totals() == want, 15)
    check("one that OpenCode hasn't folded in yet", srv.totals(), want)
    db.execute("INSERT INTO session_message SELECT 'm4', session_id, type, time_created, data FROM session_message WHERE id = 'm3'")
    db.commit()
    want["go"] = (303, 0, 53, 700)
    until(lambda: srv.totals() == want, 15)
    check("and the next one after it", srv.totals(), want)
    db.close()
    devins_database(srv, home, want)
    zcodes_database(srv, home, want)
    plans = {p["id"]: p for p in srv.ask("GET", "/v1/now")[1]["plans"]}
    check("Limits leaves out an agent that has none", sorted(plans), ["agy", "claude", "codex", "go", "zcode"])
    check("and knows who still wants a key", [i for i in sorted(plans) if plans[i]["needs_key"]], ["go", "zcode"])
    check(
        "tokens by project", sorted(srv.totals("project")),
        ["billing-api", "garden", "lighthouse", "mobile-app", "observatory", "storefront"],
    )
    antigravity(srv, home, want)
    whole_history(srv, home, log, want)

    until(lambda: any(p["id"] == "codex" and p["limits"] for p in srv.ask("GET", "/v1/now")[1]["plans"]))
    plan = next(p for p in srv.ask("GET", "/v1/now")[1]["plans"] if p["id"] == "codex")
    check(
        "Codex's limits", (plan["plan"], [(l["kind"], l["used"]) for l in plan["limits"]]),
        ("ChatGPT Plus", [("five_hour", 82.0), ("weekly", 27.0)]),
    )
    folder_, leak, args = (home / "codex.log").read_text().splitlines()[0].split("|")
    check(
        "Codex runs bare, in Springline's folder",
        (pathlib.Path(folder_).resolve() == (folder / "agents").resolve(), leak), (True, ""),
    )
    check("and is told to send no statistics", args, "-c analytics.enabled=false app-server")

    plan = until(
        lambda: next((p
        for p in srv.ask("GET", "/v1/now")[1]["plans"] if p["id"] == "claude" and p["limits"]), None)
    )
    check(
        "Claude's limits, from Claude Code",
        (plan["plan"], plan["origin"], [(l["kind"], l["used"]) for l in plan["limits"]]),
        ("Pro", "asked", [("five_hour", 41.0), ("weekly", 63.0)]),
    )
    folder_, plugins, quiet, leak, args = (home / "claude.log").read_text().splitlines()[0].split("|")
    check(
        "Claude Code runs bare, in Springline's folder",
        (
            pathlib.Path(folder_).resolve() == (folder / "agents").resolve(),
            plugins.startswith(str(folder)), leak, "--no-session-persistence" in args,
        ),
        (True, True, "", True),
    )
    check("and is told to send nothing besides", quiet, "1")

    own = home / "own.sh"
    own.write_text("#!/bin/sh\ncat >/dev/null\necho mine\n")
    check(
        "the status line runs your own", srv.cli("statusline", "--", "sh", str(own), stdin=claude),
        (0, "mine\n"),
    )
    srv.cli(
        "statusline", "--from", "antigravity",
        stdin=(ROOT / "fixtures/antigravity-status.json").read_bytes(),
    )
    plans = {p["id"]: p for p in srv.ask("GET", "/v1/now")[1]["plans"]}
    check(
        "Claude's limits, from its status line", [l["used"] for l in plans["claude"]["limits"]],
        [12.0, 64.0],
    )
    check("Antigravity's limits, turned into used", len(plans["agy"]["limits"]), 4)
    refresh(srv, home)

    before = srv.totals()
    code = [
        srv.ask("POST", "/v1/logs", (ROOT / f"fixtures/{f}.json").read_bytes(), srv.ingest)[0]
        for f in ("claude-logs", "codex-logs") * 2
    ]
    after = srv.totals()
    check(
        "telemetry is taken",
        (code, after["claude"] != before["claude"], after["codex"] != before["codex"]),
        ([200] * 4, True, True),
    )
    srv.ask("POST", "/v1/logs", (ROOT / "fixtures/claude-logs.json").read_bytes(), srv.ingest)
    check("the same telemetry twice counts once", srv.totals(), after)
    check("telemetry that isn't JSON", srv.ask("POST", "/v1/logs", b"\x00\x01", srv.ingest)[0], 400)

    chosen = lambda: [srv.ask("GET", "/v1/settings")[1][key] for key in ("level", "amounts")]
    check("limits show what each look chooses at first", chosen()[1], "auto")
    changed = {**srv.ask("GET", "/v1/settings")[1], "level": 65, "amounts": "left"}
    check("settings are kept", (srv.ask("PUT", "/v1/settings", changed)[0], chosen()), (200, [65, "left"]))
    code, lines = srv.ask("GET", "/v1/connect/claude")
    check(
        "the lines to add for Claude",
        (code, lines["file"], srv.ingest in lines["text"], srv.client in lines["text"]),
        (200, "~/.claude/settings.json", True, False),
    )
    check("OpenCode needs no lines", srv.ask("GET", "/v1/connect/go")[0], 404)
    check("it says whose server it is", srv.ask("GET", "/v1/hello"), (200, {"app": "springline"}))
    check("but only to its own app", srv.ask("GET", "/v1/hello", token="another")[0], 401)
    check("an agent's token can't stop the server", srv.ask("POST", "/v1/stop", token=srv.ingest)[0], 401)
    check("the terminal shows limits", "Codex  ChatGPT Plus" in srv.cli("now")[1], True)
    check("the terminal shows tokens", "claude" in srv.cli("usage", "7", "agent")[1], True)

    check("the app can stop the server", (srv.ask("POST", "/v1/stop")[0], srv.proc.wait(5)), (204, 0))
    data = b"".join(p.read_bytes() for p in folder.rglob("*") if p.is_file())
    check("no prompt text in the data", b"SECRET" in data, False)
    check("no address in the data", re.findall(rb"[\w.+-]+@[\w-]+\.\w+", data), [])
    check(
        "the data file is sound",
        sqlite3.connect(folder / "springline.db").execute("PRAGMA integrity_check").fetchone()[0], "ok",
    )
    check("a command with no server says so", srv.cli("now")[0], 1)
    srv.start()
    check("everything is still there after a restart", srv.totals(), after)
    check("the settings too", chosen(), [65, "left"])


def antigravity(srv, home, want):
    app = home / ".gemini/antigravity/conversations"
    source = lambda: next(s for s in srv.ask("GET", "/v1/sources")[1] if s["id"] == "agy")
    check(
        "reading leaves nothing beside Antigravity's files", sorted(p.name for p in app.iterdir()),
        ["a1.db", "pipe.db"],
    )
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
    check(
        "files that can't be read are told",
        (source()["error"].startswith("2 Antigravity conversations"), srv.totals() == want), (True, True),
    )
    check("an encrypted one is told apart", source()["sealed"], 1)
    for n in ("old.pb", "bad.db", "new.db"):
        (app / n).unlink()
    until(lambda: not source()["error"], 15)
    check("and no longer once they're gone", source()["error"], "")
    tags = {s["id"]: (s["limits"], s["tokens"]) for s in srv.ask("GET", "/v1/sources")[1]}
    check(
        "the labels say what was read", (tags["agy"], tags["go"], tags["codex"][1]),
        (("official", "local"), ("none", "local"), "local"),
    )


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
    all_ = {**want, "codex": (100 + 400 + 500 + 500, 0, 50 + 125, 900 + 2100), "claude": (40, 80, 22, 400), "zcode": (231, 31, 72, 1063)}
    until(lambda: srv.totals(every=True) == all_, 15)
    check("files of any age count, and a fork's copies count once", srv.totals(every=True), all_)
    check("the last 30 days stay as they were", srv.totals(), want)
    check("a copy has the time of the original", first()["codex"], old)
    code, u = srv.ask("GET", f"/v1/usage?from=0&to={NOW + 1}")
    check(
        "all of it comes in weeks",
        (code, u["bucket"], 56 <= len(u["buckets"]) <= 58, u["from"] <= NOW - 390 * 86400),
        (200, "week", True, True),
    )
    codex = lambda: next(s for s in srv.ask("GET", "/v1/sources")[1] if s["id"] == "codex")
    check(
        "a damaged file is told", (codex()["error"], codex()["left"]),
        ("One Codex session file couldn't be read, so its tokens are missing.", 0),
    )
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
    # It says its version first, so that is two lines for each question. It isn't asked twice within a minute.
    check("Antigravity was asked in the first round, and since then nobody was", (lines("agy.log"), lines("claude.log")), (2, 1))
    until(lambda: time.time() - plans()["agy"]["asked_at"] > 61, 70)
    asked = lines("claude.log")
    check("an agent's token can't refresh", srv.ask("POST", "/v1/refresh", token=srv.ingest)[0], 401)
    for _ in range(3):
        srv.ask("POST", "/v1/refresh")
    check("it says that it's asking", now()["asking"], True)
    until(lambda: not now()["asking"], 20)
    check(
        "three presses at once ask once", (now()["asking"], lines("agy.log"), lines("claude.log") - asked), (False, 4, 1),
    )
    check("agy keeps no log of it", (home / "agy.log").read_text().splitlines()[1::2], ["--log-file /dev/null usage --json"] * 2)
    p = plans()
    check(
        "Antigravity's limits, from agy",
        (p["agy"]["origin"], sorted((l["pool"], l["kind"], l["used"]) for l in p["agy"]["limits"])),
        ("asked", [("gemini", "five_hour", 0.0), ("gemini", "weekly", 60.0)]),
    )
    check("Claude's limits are fresh again", [l["used"] for l in p["claude"]["limits"]], [41.0, 63.0])
    (home / "claude.out").touch()
    srv.ask("POST", "/v1/refresh")
    until(lambda: not now()["asking"], 20)
    p = plans()
    check(
        "one that fails keeps its numbers and says why",
        ([l["used"] for l in p["claude"]["limits"]], p["claude"]["error"]),
        ([41.0, 63.0], "Claude Code gave no limits this time"),
    )
    check("and doesn't hide the others", (p["codex"]["error"], len(p["codex"]["limits"])), ("", 2))
    check("agy runs once a minute at most", lines("agy.log"), 4)
    check(
        "no agent gets the server's own memory setting", set((home / "setting.log").read_text().splitlines()),
        {"codex without", "claude without", "agy without"},
    )


sys.exit(main())
