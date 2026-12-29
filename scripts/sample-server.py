#!/usr/bin/env python3
"""Stands in for the server with a made-up day, so that the real app can be looked at without
anyone's own numbers.

    scripts/sample-server.py FOLDER PORT ['{"out": true}']

FOLDER is where the app looks for its token (SPRINGLINE_HOME). The last word is a pose, as in
sample_day.py. Everything the app asks for is printed, which check-window.py looks at.
"""
import datetime, http.server, json, os, pathlib, sys, threading, time, urllib.parse

import sample_tokens
from sample_day import sample_day

POSE = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
DAY = sample_day(POSE, time.time())
DAY["now"]["change"] = 1


class Changes:
    """Counts the changes, so that every open stream can wait for the next one."""

    def __init__(self):
        self.count, self.alert = 0, None
        self.news = threading.Condition()

    def tell(self, alert=None):
        with self.news:
            self.count, self.alert = self.count + 1, alert
            self.news.notify_all()

    def wait_after(self, seen):
        with self.news:
            self.news.wait_for(lambda: self.count != seen)
            return self.count


CHANGES = Changes()


def tokens(what, query):
    """The answers for the Tokens page. After each refresh the newest session has a few more tokens."""
    now = DAY["now"]["at"]
    told = list(sample_tokens.replies(now, True, bool(POSE.get("every"))))
    if POSE.get("alone"):
        told = [reply for reply in told if reply[2] == POSE["alone"]]
    if POSE.get("more"):
        at, *who, sums = told[-1]
        told.append((at, *who, (0, 0, 400_000 * POSE["more"], 0)))
    only = {key: query[key][0] for key in ("agent", "project", "model") if key in query}
    if what == "ledger":
        # Whatever is new is of today or, just after midnight, of yesterday.
        start = sample_tokens.day_of(now) - 1 if "since" in query else 0
        return {**sample_tokens.ledger(told, now, start), "change": DAY["now"]["change"]}
    if what == "minutes":
        days = [int(day) for day in query["days"][0].split(",")]
        return {**sample_tokens.minutes(told, now, days), "change": DAY["now"]["change"]}
    if what == "week":
        return sample_tokens.week(told, now, only)
    return sample_tokens.shares(told, DAY["now"]["plans"])


def usage(query):
    start = int(query["from"][0])
    days = 0
    if start:
        days = (datetime.date.today() - datetime.date.fromtimestamp(start)).days + 1
    pays = {price["agent"]: [] for price in DAY["settings"]["plan_prices"]}
    pose = {**POSE, "days": days, "by": query["by"][0], "agent": query.get("agent", [None])[0], "pays": pays}
    day = sample_day(pose, time.time())["usage"]
    for _ in range(POSE.get("more", 0)):
        day["cells"][0][-1]["output"] += 400_000
        day["groups"][0]["sum"]["output"] += 400_000
        if day["month"]:
            # At $10 for a million.
            day["month"][-1]["cost"]["output"] += 4_000_000_000
    return day


def ask(plan, seconds):
    """One agent is asked and takes this long. A pose can have it fail."""
    plan["asking_since"] = int(time.time())
    CHANGES.tell()
    time.sleep(seconds)
    now = int(time.time())
    plan.update(asking_since=None, asked_at=now, next_at=next_round(now), wants_break=False)
    fails = plan["id"] in POSE.get("fails", [])
    for source in DAY["sources"]:
        if source["id"] == plan["id"]:
            source["error"] = "It gave no answer." if fails else ""
    plan["error"] = "It gave no answer." if fails else ""
    if not fails:
        plan["read_at"] = now
        for limit in plan["limits"]:
            limit["dry_at"] = limit["dry_at"] and limit["dry_at"] - 120
    CHANGES.tell()


def next_round(began):
    """When the round after one that began then begins, as the settings have it."""
    minutes = DAY["settings"]["check_every"]
    return began + 60 * minutes if minutes else None


def ask_all():
    """One round: asks every agent at the same time, for a second and a half or for as long as the pose has in `slow`.
    Then every forecast is two minutes earlier, as with nearly every answer of an agent."""
    began, slow = int(time.time()), POSE.get("slow", {})
    DAY["now"]["next_at"] = next_round(began)
    all_ = [threading.Thread(target=ask, args=(plan, slow.get(plan["id"], 1.5))) for plan in DAY["now"]["plans"]]
    for one in all_:
        one.start()
    for one in all_:
        one.join()
    DAY["now"].update(asking=False, round_at=began)
    CHANGES.tell()


def refresh():
    DAY["now"]["asking"] = True
    CHANGES.tell()
    threading.Thread(target=ask_all, daemon=True).start()


def go_round():
    """With `rounds` in the pose, a round begins by itself when its time has come, as in the real server."""
    while True:
        time.sleep(0.5)
        if DAY["now"]["next_at"] and DAY["now"]["next_at"] <= time.time() and not DAY["now"]["asking"]:
            ask_all()


def count():
    """Looks busy for as long. Then the newest hour has a few more tokens."""

    def done():
        DAY["now"].update(counting=False, counted_at=int(time.time()), change=DAY["now"]["change"] + 1)
        POSE["more"] = POSE.get("more", 0) + 1
        CHANGES.tell()

    DAY["now"]["counting"] = True
    CHANGES.tell()
    threading.Timer(1.5, done).start()


class Answers(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def answer(self):
        body = self.rfile.read(int(self.headers.get("content-length", 0))).decode()
        print(f"{self.command} {self.path} {body}".strip(), flush=True)
        url = urllib.parse.urlsplit(self.path)
        _, _, what, *rest = url.path.split("/") + [""]
        id = rest[0]
        if what in POSE.get("failing", []):
            self.send_response(500)
            self.send_header("content-length", "0")
            self.end_headers()
        elif what == "now":
            on = [source["id"] for source in DAY["sources"] if source["enabled"]]
            self.send({**DAY["now"], "plans": [plan for plan in DAY["now"]["plans"] if plan["id"] in on]})
        elif what == "usage":
            self.send(usage(urllib.parse.parse_qs(url.query)))
        elif what in ("ledger", "minutes", "week", "shares"):
            self.send(tokens(what, urllib.parse.parse_qs(url.query, keep_blank_values=True)))
        elif what == "settings":
            if self.command == "PUT":
                DAY["settings"].update(json.loads(body))
                for one in (DAY["now"], *DAY["now"]["plans"]):
                    one["next_at"] = next_round(DAY["now"]["round_at"])
                CHANGES.tell()
            self.send(DAY["settings"])
        elif what == "sources":
            for source in DAY["sources"]:
                if source["id"] == id:
                    change = json.loads(body)
                    if change["enabled"] is not None:
                        source["enabled"] = change["enabled"]
                    if change["key"] is not None:
                        source["has_key"], source["key_site"] = change["key"] != "", change["site"] or ""
                    CHANGES.tell()
            self.send(DAY["sources"])
        elif what == "connect":
            text = '{\n  "statusLine": "springline statusline"\n}\n'
            self.send({"id": id, "file": "~/.agent/settings.json", "text": text})
        elif what == "news":
            # Only for tests: Codex has used this much by now, or there is an alert to show.
            news = json.loads(body)
            if "used" in news:
                codex = next(plan for plan in DAY["now"]["plans"] if plan["id"] == "codex")
                codex["limits"][0]["used"] = news["used"]
            CHANGES.tell(news.get("alert"))
            self.send(None, 204)
        elif what == "hello":
            self.send({"app": "springline"})
        elif what == "watch":
            self.send(None, 204)
        elif what == "refresh":
            count() if id == "tokens" else refresh()
            self.send(None, 204)
        elif what == "stream":
            self.stream()
        else:
            self.send(None, 404)

    do_GET = do_POST = do_PUT = do_PATCH = answer

    def send(self, value, status=200):
        body = b"" if value is None else json.dumps(value).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        if status != 204:
            self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def stream(self):
        """Tells the app about each change for as long as it listens."""
        self.close_connection = True
        self.send_response(200)
        self.send_header("content-type", "text/event-stream")
        self.send_header("connection", "close")
        self.end_headers()
        seen = CHANGES.count
        try:
            self.wfile.write(b": hello\n\n")
            while True:
                seen = CHANGES.wait_after(seen)
                kind, data = ("alert", CHANGES.alert) if CHANGES.alert else ("changed", {})
                self.wfile.write(f"event: {kind}\ndata: {json.dumps(data)}\n\n".encode())
        except OSError:
            pass  # The app has gone.

    def log_message(self, *_):
        pass


def main():
    folder, port = pathlib.Path(sys.argv[1]), int(sys.argv[2])
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Answers)
    # Written last: who waits for the token can ask at once.
    token = os.open(folder / "client-token", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(token, "w") as file:
        file.write("sample")
    if POSE.get("rounds"):
        threading.Thread(target=go_round, daemon=True).start()
    server.serve_forever()


if __name__ == "__main__":
    main()
