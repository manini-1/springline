#!/usr/bin/env python3
"""Checks the server's part of the first minute against a made-up home folder: that nothing is opened before the
choice, that the newest is read first, and that neither the order nor a stop halfway changes what is counted.

    scripts/check-first.py path/to/springline
"""
import collections, os, pathlib, shutil, sqlite3, sys, tempfile, threading, time

# Many replies in small files: here only their number takes time.
os.environ.setdefault("SPRINGLINE_PADDING", "500")
os.environ.setdefault("SPRINGLINE_TIMES", "4")

import first_minute
from first_minute import TIMES
from made_up import NOW, Server, check, free_port, install_agents, result, until
from sample_tokens import replies

DAY = 86_400
FOLDERS = (".claude", ".codex", ".gemini", ".local/share/opencode")
YEAR_AGO = NOW - 365 * DAY


def touched(home):
    """Which of the agents' files and folders someone has opened since `forget`. macOS writes that down for whatever
    was opened last before it was changed, so `forget` puts that far back. Asking whether something exists or how
    long it is leaves no trace."""
    def look(path):
        # Before the listing here, which opens a folder too.
        if path.stat().st_atime > YEAR_AGO + DAY:
            yield str(path.relative_to(home))
        if path.is_dir():
            for inside in sorted(path.iterdir()):
                yield from look(inside)

    return [name for f in FOLDERS for name in look(home / f)]


def forget(home):
    # The folders come last, from the deepest up: listing them here opens them too.
    every = [p for f in FOLDERS for p in [home / f, *(home / f).rglob("*")]]
    for path in sorted(every, key=lambda p: -len(p.parts)):
        os.utime(path, (YEAR_AGO, path.stat().st_mtime))


def expected(since=0):
    """What the made-up files hold, added up here and not by Springline."""
    sums, place = collections.defaultdict(lambda: [0] * 4), collections.Counter()
    for at, session, agent, _, _, (fresh, write, output, read) in replies(first_minute.NOW, False, False):
        n = TIMES if agent in ("claude", "codex") else 1
        part = [x // n for x in (fresh, write, output, read)]
        if agent == "codex":
            part = [(fresh + write + read) // n - read // n, 0, output // n, read // n]
        elif agent == "agy":
            part = [fresh + write, 0, output, read]
        for i in range(n):
            if at + (i if agent in ("claude", "codex") else 0) >= since:
                sums[agent] = [a + b for a, b in zip(sums[agent], part)]
                # See `codex_file`, which counts on through the session.
                sums[agent][0] += place[session] * TIMES + i if agent == "codex" else 0
        place[session] += 1
    return {agent: tuple(sum) for agent, sum in sums.items()}


def totals(srv, since=0):
    _, u = srv.ask("GET", f"/v1/usage?from={since}&to={NOW + 3600}&by=agent")
    return {g["key"]: tuple(g["sum"][k] for k in ("fresh", "cache_write", "output", "cache_read")) for g in u["groups"]}


def now(srv):
    return srv.ask("GET", "/v1/now")[1]


def finished(srv):
    return until(lambda: not now(srv)["counting"] and not now(srv)["reading"], 90)


def open_server(home):
    srv = Server(home, free_port())
    until(lambda: srv.ask("GET", "/v1/sources")[0] == 200)
    return srv


def before_the_choice(home):
    forget(home)
    srv = open_server(home)
    try:
        found = {s["id"]: (s["found"], s["enabled"]) for s in srv.ask("GET", "/v1/sources")[1]}
        check("the agents on this Mac are found", [i for i, (here, _) in found.items() if here], ["claude", "codex", "go", "agy"])
        check("and none of them is on", any(on for _, on in found.values()), False)
        # Everything that could make it begin by mistake.
        srv.ask("POST", "/v1/refresh")
        srv.ask("POST", "/v1/refresh/tokens")
        srv.count_by_itself()
        time.sleep(12)
        check("before the choice no file or folder of an agent is opened", touched(home), [])
        started = [name for name in ("codex.log", "claude.log", "agy.log", "setting.log") if (home / name).exists()]
        check("and no program of an agent is started", started, [])
        check("and nothing is stored", (now(srv)["setup"], now(srv)["plans"], totals(srv)), (False, [], {}))
        check("an agent's token can't begin", srv.ask("POST", "/v1/begin", {"agents": ["claude"], "history": True}, token=srv.ingest)[0], 401)
        check("nor can an agent that nobody knows", srv.ask("POST", "/v1/begin", {"agents": ["grok"], "history": True})[0], 400)

        # Only the limits.
        check("one press is enough", srv.ask("POST", "/v1/begin", {"agents": ["claude", "codex"], "history": False})[0], 200)
        plans = until(lambda: (p := {p["id"]: len(p["limits"]) for p in now(srv)["plans"]}) if (p := {p["id"]: len(p["limits"]) for p in now(srv)["plans"]}).get("claude") and p.get("codex") else None)
        check("then the limits come", plans, {"claude": 2, "codex": 2})
        check("and only of those who were chosen", (home / "agy.log").exists(), False)
        settings = srv.ask("GET", "/v1/settings")[1]
        names = ("setup", "reads_history", "counts_by_itself", "alert_dry", "alert_near", "alert_back")
        check("and nothing goes on by itself", [settings[k] for k in names], [True, False, False, False, False, False])
        srv.ask("POST", "/v1/refresh/tokens")
        time.sleep(2)
        opened = [p for p in touched(home) if (home / p).is_file()]
        check("only the limits: still no file is opened", (opened, totals(srv)), ([], {}))
        # The proof that the check above would see it.
        srv.ask("PUT", "/v1/settings", {**settings, "reads_history": True})
        finished(srv)
        want = {agent: sum for agent, sum in expected().items() if agent in ("claude", "codex")}
        check("whoever wants the history later gets all of it", totals(srv), want)
        # Looking opened the folders, so only files count from here on.
        seen = [p for p in touched(home) if (home / p).is_file()]
        check("and that does open files", any(p.endswith(".jsonl") for p in seen), True)
        check("but not those of an agent that is off", [p for p in seen if p.startswith((".gemini", ".local"))], [])
    finally:
        srv.stop()


def newest_first(home):
    """All of it in one go, watched on the way."""
    srv = open_server(home)
    try:
        srv.ask("POST", "/v1/begin", {"agents": ["claude", "codex", "go", "agy"], "history": True})
        week, shares, early = NOW - 6 * DAY, [], None
        while (n := now(srv))["counting"] or n["reading"]:
            r = n["reading"]
            if r and r["whole"]:
                shares.append(r["done"] / r["whole"])
                if early is None and 0 < r["from"] <= week:
                    early = (totals(srv, week), r["done"] / r["whole"])
            time.sleep(0.1)
        check("this week is complete long before the rest", early and (early[0], early[1] < 0.5), (expected(week), True))
        check("how far it is only grows", shares, sorted(shares))
        check("everything is counted, once", totals(srv), expected())
    finally:
        srv.stop()


def oldest_first_with_a_stop(home):
    """The same replies in the other order, and with an end in the middle."""
    files = sorted((p for f in FOLDERS for p in (home / f).rglob("*") if p.is_file()), key=lambda p: p.stat().st_mtime)
    times = [p.stat().st_mtime for p in files]
    for path, at in zip(files, reversed(times)):
        os.utime(path, (at, at))
    srv = open_server(home)
    srv.ask("POST", "/v1/begin", {"agents": ["claude", "codex", "go", "agy"], "history": True})
    share = lambda: (r := now(srv)["reading"]) and r["whole"] and r["done"] / r["whole"]
    halfway = until(lambda: (share() or 0) > 0.2, 60)
    srv.proc.kill()
    srv.proc.wait()
    srv.start()
    n = now(srv)
    check("a stop in the middle doesn't bring the welcome back", (halfway, n["setup"], n["counting"]), (True, True, True))
    finished(srv)
    check("it goes on where it stopped, and the order changes no total", totals(srv), expected())
    check("macOS is told of no agent's alert", srv.ask("GET", "/v1/settings")[1]["alert_dry"], False)
    srv.stop()

    # Settings from before the first minute, and data without any settings.
    for name, change in {
        "someone with older settings never sees the welcome": "UPDATE setting SET value = json_remove(value, '$.reads_history')",
        "nor does someone with data and no settings": "DELETE FROM setting WHERE key = 'settings'",
    }.items():
        db = sqlite3.connect(home / ".springline/springline.db")
        db.execute(change)
        db.commit()
        db.close()
        srv.start()
        settings = srv.ask("GET", "/v1/settings")[1]
        check(name, (now(srv)["setup"], settings["reads_history"], totals(srv) == expected()), (True, True, True))
        srv.stop()


def main():
    with tempfile.TemporaryDirectory() as d:
        first = pathlib.Path(d) / "one"
        first.mkdir()
        first_minute.make_home(first)
        shutil.rmtree(first / "bin")
        install_agents(first)
        homes = [first] + [pathlib.Path(d) / name for name in ("two", "three")]
        for home in homes[1:]:
            shutil.copytree(first, home)
        # Beside each other, because each mostly waits.
        parts = [threading.Thread(target=run_part, args=pair) for pair in zip((before_the_choice, newest_first, oldest_first_with_a_stop), homes)]
        for part in parts:
            part.start()
        for part in parts:
            part.join()
    return result()


def run_part(work, home):
    """One that breaks off has failed: a thread tells nobody."""
    try:
        work(home)
    except BaseException as e:
        check(f"{work.__name__} came to its end", repr(e), "")


if __name__ == "__main__":
    sys.exit(main())
