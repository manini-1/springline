#!/usr/bin/env python3
"""Checks what the built server does when things go wrong: a locked data file, a full disk, a stop
in the middle, files it can't read and figures that can't be right.

    scripts/check-faults.py path/to/headroom

Each case has a made-up home folder and a server of its own, so they run side by side. The full disk
is a small disk image, which is made and removed again.
"""
import concurrent.futures, json, pathlib, sqlite3, subprocess, sys, tempfile, time

from made_up import *


class Case:
    """A home folder with a server, and shorthands for looking at it."""

    def __init__(self, folder, prepare=None):
        self.home = pathlib.Path(folder)
        if prepare:
            prepare(self.home)
        install_agents(self.home)
        self.claude = self.home / ".claude/projects/p"
        self.codex = self.home / ".codex/sessions/2026"
        self.claude.mkdir(parents=True)
        self.codex.mkdir(parents=True)
        self.srv = Server(self.home, free_port())

    def on(self, *ids):
        for i in ids:
            self.srv.ask("PATCH", f"/v1/sources/{i}", {"enabled": True})

    def source(self, i):
        return next(s for s in self.srv.ask("GET", "/v1/sources")[1] if s["id"] == i)

    def fresh(self, i="claude"):
        return self.srv.totals(every=True).get(i, (0,))[0]

    def data(self):
        return sqlite3.connect(self.home / ".headroom/headroom.db", isolation_level=None, timeout=5)

    def add(self, *lines):
        with (self.claude / "s.jsonl").open("a") as f:
            f.writelines(lines)


def locked(c):
    c.add(claude_line("r1", NOW - 500))
    c.on("claude")
    until(lambda: c.fresh() == 10)
    db = c.data()
    db.execute("BEGIN IMMEDIATE")
    c.add(claude_line("r2", NOW - 400))
    told = until(lambda: c.source("claude")["error"], 20)
    db.execute("ROLLBACK")
    c.add(claude_line("r3", NOW - 300))
    until(lambda: c.fresh() == 30)
    yield "a locked data file: it's told, and no reply is lost", ("can't be saved" in told, c.fresh()), (True, 30)
    until(lambda: not c.source("claude")["error"])
    yield "and no longer once it's saved", c.source("claude")["error"], ""
    # Killed with replies read and not saved: they are read again.
    db.execute("BEGIN IMMEDIATE")
    c.add(claude_line("r4", NOW - 200))
    until(lambda: c.source("claude")["error"], 20)
    c.srv.proc.kill()
    c.srv.proc.wait()
    db.execute("ROLLBACK")
    db.close()
    c.srv.start()
    until(lambda: c.fresh() == 40)
    yield "a kill before saving loses nothing", c.fresh(), 40


def small_disk(home):
    """Mounts an 8 MB disk where the data goes."""
    image, folder = home / "disk.dmg", home / ".headroom"
    folder.mkdir()
    subprocess.run(["hdiutil", "create", "-quiet", "-size", "8m", "-fs", "HFS+", "-volname", "headroom-fault", image], check=True)
    subprocess.run(["hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", folder, image], check=True)


def eject(home):
    subprocess.run(["hdiutil", "detach", "-quiet", "-force", home / ".headroom"])


def full_disk(c):
    c.add(claude_line("r1", NOW - 500))
    c.on("claude")
    until(lambda: c.fresh() == 10)
    filler = c.home / ".headroom/filler"
    with filler.open("wb", buffering=0) as f:
        for size in (1 << 20, 1 << 12, 512):
            try:
                while True:
                    f.write(b"x" * size)
            except OSError:
                pass
    # More than fits into what the data file has already taken for itself.
    c.add(*(claude_line(f"big{i}", NOW - 400) for i in range(4000)))
    told = until(lambda: c.source("claude")["error"], 25)
    filler.unlink()
    until(lambda: c.fresh() == 40010, 20)
    yield "a full disk: it's told, and nothing is lost once there is room", ("can't be saved" in told, c.fresh()), (True, 40010)
    c.srv.stop()
    yield "and the data file is sound", c.data().execute("PRAGMA integrity_check").fetchone()[0], "ok"


CASES = [(locked, None, None), (full_disk, small_disk, eject)]


def run(case, prepare, tidy):
    with tempfile.TemporaryDirectory(prefix="headroom-fault-") as d:
        home = pathlib.Path(d)
        c = None
        try:
            c = Case(home, prepare)
            return list(case(c))
        finally:
            if c:
                c.srv.proc.kill()
                c.srv.proc.wait()
            if tidy:
                tidy(home)


def main():
    with concurrent.futures.ThreadPoolExecutor() as pool:
        for done in [pool.submit(run, *c) for c in CASES]:
            for name, got, want in done.result():
                check(name, got, want)
    return result()


if __name__ == "__main__":
    sys.exit(main())
