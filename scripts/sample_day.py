#!/usr/bin/env python3
"""A made-up day in the server's own format, for the pictures and for sample-server.py.

    scripts/sample_day.py '{"screen": "tokens", "days": 30}' > pose.json

A pose says what shots/main.blood should draw. These keys change the day itself:

    days     1, 7, 30, or 0 for the whole history
    by       "agent", "model" or "project"
    out      Codex has used up its 5-hour limit
    asking   limits are being asked for, and Antigravity gave none
    down     the server stopped answering a while ago
    first    the app opens for the first time
    reading  the agents' files aren't read to the end yet
    long     names that are longer than usual
    every    every agent is on this Mac, not only the first four
    nobody   no agent is
    wrong    the id of an agent that gave no answer
    off      the id of an agent that isn't read
    agent    the id of an agent whose own page shows, with only its tokens
    case     one of the unusual days below, such as "old"
    tokens   what someone chose on the Tokens page, see `Tokens` in shots/main.blood
    pays     what someone pays for their plans: for each agent's id a list of [dollars, "month" or "year", days ago that it
             began], the newest first and the oldest without the last part
"""
import datetime, json, math, os, sys, time

# These only change the day. The rest of a pose is passed on to the picture.
DAY_ONLY = ("first", "out", "asking", "reading", "long", "case", "amounts", "every", "wrong", "off", "nobody", "minutes", "counted", "gap", "itself", "unread", "without", "pays")

NAMES = {
    "agent": ["claude", "codex", "go", "agy"],
    "model": ["claude-opus-5-6", "gpt-5.6-sol", "glm-5.4", "gemini-4-neon", "claude-sonnet-5-6"],
    "project": ["storefront", "mobile-app", "billing-api", "scripts"],
}
# The agents that are only there with `every`: how often each replies, and how much.
MORE = {"devin": (0.35, 0.9), "zcode": (0.4, 0.8)}
# Where the replies of Devin count, which don't say what project they were for.
NO_PROJECT = len(NAMES["project"])
# How many tokens of each kind a reply of size 1 has.
KINDS = {"fresh": 62_000, "output": 31_000, "cache_write": 88_000, "cache_read": 1_350_000}


class Dice:
    """Numbers from 0 to 1 that look random and are the same in every run, so that pictures are too."""

    def __init__(self, seed):
        self.seed = seed

    def roll(self):
        self.seed = self.seed * 16_807 % 2_147_483_647
        return self.seed / 2_147_483_647


class Clock:
    """The day is 23 December 2026, 14:20. With `around`, all of it moves to lie around that time."""

    def __init__(self, around=None):
        self.today = datetime.date.fromtimestamp(around) if around else datetime.date(2026, 12, 23)
        written = self.time(23, 14, 20)
        self.now = int(around) if around else written
        self.shift = self.now - written

    def time(self, day, hour=0, minute=0, month=12, year=2026):
        """A local time, moved by whole days. A day or month past the end counts on into the next."""
        month += self.today.month - 12
        years, month = divmod(month - 1, 12)
        first = datetime.datetime(year + self.today.year - 2026 + years, month + 1, 1, hour, minute)
        return int((first + datetime.timedelta(days=day + self.today.day - 23 - 1)).timestamp())

    def window(self, *when):
        """A time that keeps its distance from now, for when a limit starts and resets."""
        return self.time(*when) + self.shift


def rounded(x):
    return math.floor(x + 0.5)


def plans(pose, clock):
    """Each plan with its limits: kind, start, reset, percent used, and the pool where there are two."""
    at, now = clock.window, clock.now
    all_plans = [
        plan("codex", "Codex", "ChatGPT Plus", now - ROUND, [
            ("five_hour", at(23, 12), at(23, 17), 100 if pose.get("out") else 82, ""),
            ("weekly", at(21, 10), at(28, 10), 30 if pose.get("out") else 27, ""),
        ]),
        plan("claude", "Claude", "Max", now - ROUND, [
            ("five_hour", at(23, 11), at(23, 16), 38, ""),
            ("weekly", at(18, 9), at(25, 9), 61, ""),
        ]),
        plan("go", "OpenCode Go", "", now - ROUND, [
            ("five_hour", at(23, 13, 5), at(23, 18, 5), 12, ""),
            ("weekly", at(21, 2), at(28, 2), 30, ""),
            ("monthly", at(6), at(6, 0, 0, 1, 2027), 41, ""),
        ]),
        plan("agy", "Antigravity", "Google AI Pro", now - ROUND, [
            ("five_hour", at(23, 12, 40), at(23, 17, 40), 24, "gemini"),
            ("weekly", at(20, 8), at(27, 8), 35, "gemini"),
            ("five_hour", at(23, 13, 30), at(23, 18, 30), 15, "3p"),
            ("weekly", at(20, 8), at(27, 8), 41, "3p"),
        ]),
    ]
    _, _, go, agy = all_plans
    if pose.get("long"):
        go["name"], go["plan"] = "OpenCode Go for Teams", "Business plan with extra usage"
        agy["plan"] = "Google AI Ultra for Business"
    if pose.get("every"):
        all_plans.append(plan("zcode", "ZCode", "", now - ROUND, [
            ("five_hour", at(23, 11, 50), at(23, 16, 50), 34, ""), ("monthly", at(1), at(1, 0, 0, 1, 2027), 9, "tools"),
        ]))
    if pose.get("asking"):
        agy["limits"], agy["read_at"], agy["error"] = [], None, "Antigravity isn't signed in. Run agy in a terminal to sign in"
    for p in all_plans:
        if pose.get("down"):
            p["read_at"] = p["asked_at"] = at(23, 13, 52)
        p["next_at"] = None if pose.get("down") or not every(pose) else now + every(pose) - ROUND
        p["limits"] = [limit(p, now, *told) for told in p["limits"]]
    for p in all_plans:
        if p["id"] == pose.get("wrong"):
            p.update(error="It didn't answer within 20 seconds.", read_at=now - 1_140, asked_at=now - 180, next_at=now + 1_020)
    if pose.get("case"):
        CASES[pose["case"]](all_plans, now)
    for one in all_plans:
        if one["id"] in pose.get("without", ()):
            one.update(limits=[], error="The key was refused.", read_at=None)
    return all_plans


def old(plans, now):
    """Every limit has reset since it was last read."""
    for p in plans:
        p["read_at"] = now - 3 * 86_400
        for one in p["limits"]:
            one.update(state="Unknown", read_at=p["read_at"], resets_at=now - 7_200, starts_at=None, elapsed=None,
                       dry_at=None, at_reset=None)


def unused(plans, now):
    """No short limit has been used yet, so its window hasn't begun."""
    for one in (one for p in plans for one in p["limits"] if one["kind"] == "five_hour"):
        one.update(used=0, state="Fine", starts_at=now, resets_at=now + 18_000, elapsed=0, dry_at=None,
                   at_reset=None, points=[])


def used_up(plans, now):
    """Nothing is left anywhere."""
    for one in (one for p in plans for one in p["limits"]):
        for point in one["points"]:
            point["used"] *= 100 / one["used"]
        one.update(used=100, state="Out", dry_at=now, at_reset=None)


def hurried(plans, now):
    """Nearly every limit runs out before its reset, some very soon, and one is just past an even pace."""
    for one, (used, away) in zip((one for p in plans for one in p["limits"]), HURRIED):
        if away: one.update(used=used, state="Low", dry_at=now + away * 60, at_reset=130)


def missing(plans, now):
    """Two plans have no limits yet, and one only its old ones."""
    for p in plans[:2]:
        p.update(limits=[], read_at=None)
    plans[0]["error"] = "Codex isn't signed in."
    plans[2]["error"] = "OpenCode didn't answer. The last limits it gave are shown."
    plans[3].update(origin="pushed", read_at=now - 2 * 86_400)


def refused(plans, now):
    """Two keys were refused, so nothing is known there, and Antigravity hasn't answered for long."""
    for p in plans:
        if p["id"] in KEYED:
            p.update(limits=[], read_at=None, asked_at=now - KEYED[p["id"]], next_at=now + 560, error=REFUSED[p["id"]])
        if p["id"] == "agy":
            p.update(read_at=now - 4_800, asked_at=now - 940, next_at=now + 2_660, error="Antigravity gave no limits this time")


def failed(plans, now):
    """Claude Code gave no answer twice, so it rests for longer, and its last figures stay."""
    claude = plans[1]
    claude.update(read_at=now - 5_400, asked_at=now - 180, next_at=now + 2_220, error="Claude Code gave no limits this time")


def pause(plans, now):
    """Claude Code was asked too often, and wants to be left alone."""
    plans[1].update(read_at=now - 1_500, asked_at=now - 300, next_at=now + 2_390, error="Claude Code was asked too often", wants_break=True)


def checking(plans, now):
    """Claude Code is taking its time."""
    plans[1]["asking_since"] = now - 6


def one(plans, now):
    del plans[1:]


def none(plans, now):
    plans.clear()


HURRIED = ((99, 1), (33, 5_000), (96, 6), (77, 1_500), (0, 0), (38, 4_000), (59, 16_000), (90, 25), (0, 0), (17, 200))
KEYED = {"go": 40, "zcode": 180}
REFUSED = {"go": "OpenCode refused the key", "zcode": "bigmodel.cn refused the key. If it comes from the other site, remove it and save it for that one"}
CASES = {f.__name__: f for f in (old, unused, used_up, hurried, missing, refused, failed, pause, checking, one, none)}
# How long it is from one round of questions to the next, and since the last one.
EVERY, ROUND = 300, 40


def every(pose):
    """The seconds between two rounds, or 0 when only Refresh asks."""
    return 60 * pose.get("minutes", EVERY // 60)


def plan(id, name, kind, read_at, limits):
    return {
        "id": id, "name": name, "plan": kind, "origin": "asked", "read_at": read_at, "error": "", "asked_at": read_at,
        "next_at": None, "asking_since": None, "wants_break": False,
        "limits": limits,
    }


def limit(plan, now, kind, starts_at, resets_at, used, pool):
    """One limit, with the forecast that the server would make and a line that climbs to `used`."""
    past = now - starts_at
    elapsed = past / (resets_at - starts_at)
    dry_at = None
    if used < 100 and elapsed >= 0.1:
        dry_at = starts_at + past * 100 / used
        if dry_at >= resets_at:
            dry_at = None
    dice = Dice(len(plan["id"]) * 97 + used)
    climbed = [0]
    for _ in range(14):
        climbed.append(climbed[-1] + 0.25 + dice.roll() * 1.5)
    return {
        "id": f"{plan['id']}.{pool}.{kind}", "kind": kind, "pool": pool, "used": used,
        "state": "Out" if used >= 100 else "Low" if dry_at or used >= 95 else "Fine",
        "read_at": plan["read_at"], "starts_at": starts_at, "resets_at": resets_at,
        "dry_at": rounded(dry_at) if dry_at else None,
        "at_reset": None if used >= 100 or dry_at else used / elapsed, "elapsed": elapsed,
        "points": [
            {"at": rounded(starts_at + past * i / 14), "used": c / climbed[-1] * used}
            for i, c in enumerate(climbed)
        ],
    }


def replies(clock):
    """The tokens of 30 days, as (days ago, hour, where they count in each group, tokens by kind)."""
    dice = Dice(7)
    for ago in range(29, -1, -1):
        weekday = datetime.date.fromtimestamp(clock.time(23 - ago)).weekday()
        busy = {4: 0.25, 5: 0.6}.get(weekday, 1)
        for hour in range(8, 15 if ago == 0 else 24):
            for agent, often in enumerate([0.82, 0.5, 0.3, 0.28]):
                if dice.roll() > often * busy + 0.08:
                    continue
                size = [1.5, 1.15, 0.8, 0.65][agent] * (0.35 + dice.roll() * 1.3) * (1.25 if ago < 9 else 1)
                # Claude and Antigravity use the last model now and then.
                model = agent
                if agent == 0 and dice.roll() >= 0.62 or agent == 3 and dice.roll() >= 0.8:
                    model = 4
                r = dice.roll()
                project = 0 if r < 0.42 else 1 if r < 0.72 else 2 if r < 0.92 else 3
                places = {"agent": agent, "model": model, "project": project}
                yield ago, hour, places, {kind: size * n for kind, n in KINDS.items()}


def more_replies(clock):
    """The same for the agents in MORE, with dice of their own, so that the others' tokens stay as they are."""
    dice = Dice(11)
    for ago in range(29, -1, -1):
        for hour in range(9, 15 if ago == 0 else 22):
            for agent, (often, size) in enumerate(MORE.values(), len(NAMES["agent"])):
                if dice.roll() < often * 0.6:
                    size *= 0.35 + dice.roll() * 1.3
                    places = {"agent": agent, "model": 2, "project": 0 if agent % 2 else NO_PROJECT}
                    yield ago, hour, places, {kind: size * n for kind, n in KINDS.items()}


def weeks(count, groups):
    """The tokens of the whole history, as (week, which name, tokens by kind)."""
    dice = Dice(1_026_369_827)
    for week in range(count):
        for i in range(groups):
            # Not every name was there from the start.
            if week >= [26, 7, 0, 23, 12, 30][i]:
                size = (0.3 + dice.roll()) * [30, 24, 12, 8, 10, 14][i]
                yield week, i, {kind: size * n for kind, n in KINDS.items()}


def usage(pose, clock):
    days, by = pose["days"], pose["by"]
    names = list(NAMES[by])
    told = list(replies(clock))
    if pose.get("every") and by == "agent" or pose.get("agent"):
        names += {"agent": MORE, "project": [""]}.get(by, [])
        told += more_replies(clock)
    if pose.get("agent"):
        agent = [*NAMES["agent"], *MORE].index(pose["agent"])
        told = [reply for reply in told if reply[2]["agent"] == agent]
    if pose.get("long") and by == "project":
        names[0] = "customer-storefront-checkout-experiments-2026"
    if pose.get("gap") and by == "model":
        names[4] = "gemini-flash-preview"
    if pose.get("long") and by == "model":
        names[2] = "Open models through a self-hosted gateway"

    if days == 0:
        bucket, count = "week", 54
        starts = [clock.time(21 - 7 * (count - 1 - i)) for i in range(count)]
        used = weeks(count, len(names) if not pose.get("agent") else 3)
    elif days == 1:
        bucket, count = "hour", 15
        starts = [clock.time(23, i) for i in range(count)]
        used = ((hour, places[by], sum) for ago, hour, places, sum in told if ago == 0)
    else:
        bucket, count = "day", days
        starts = [clock.time(23 - (count - 1 - i)) for i in range(count)]
        used = (
            (count - 1 - ago, places[by], sum) for ago, _, places, sum in told if ago < count
        )

    cells = [[dict.fromkeys(KINDS, 0) for _ in starts] for _ in names]
    sums = [dict.fromkeys(KINDS, 0) for _ in names]
    for column, group, tokens in used:
        for kind, n in tokens.items():
            cells[group][column][kind] += n
            sums[group][kind] += n
    whole = lambda tokens: {kind: rounded(n) for kind, n in tokens.items()}
    if pose.get("agent"):
        # The server names only what there is.
        there = [i for i, sum in enumerate(sums) if any(sum.values())]
        names, sums, cells = ([part[i] for i in there] for part in (names, sums, cells))
        models = agent_costs(pose, clock, names, sums, told, days)
    return {
        "from": starts[0], "to": clock.now, "by": by, "bucket": bucket, "buckets": starts,
        "groups": [{"key": name, "sum": whole(sum)} for name, sum in zip(names, sums)],
        "cells": [[whole(cell) for cell in row] for row in cells], "models": models if pose.get("agent") else None,
        "month": month_costs(clock, told) if pose.get("agent") in pose.get("pays", {}) else None,
    }


def month_costs(clock, told):
    """What an agent's replies cost on each day of the month so far."""
    from sample_prices import cost
    today, parts = clock.now // 86_400, {}
    for ago, _, places, tokens in told:
        if ago >= clock.today.day:
            continue
        out = parts.setdefault(today - ago, [0] * 5)
        for i, kind in enumerate(("fresh", "cache_write", "output", "cache_read")):
            one = [0] * 4
            one[i] = 1
            for k, n in enumerate(cost(NAMES["model"][places["model"]], today, one)):
                out[k] += n * rounded(tokens[kind])
    names = ("fresh", "cache_write", "output", "cache_read", "unpriced")
    return [{"day": day, "cost": dict(zip(names, out))} for day, out in sorted(parts.items())]


def plan_prices(pose, clock):
    today = clock.now // 86_400
    return [
        {"agent": id, "cents": rounded(price[0] * 100), "yearly": price[1] == "year", "from": today - price[2] if len(price) > 2 else 0}
        for id, prices in pose.get("pays", {}).items() for price in prices
    ]


def agent_costs(pose, clock, names, sums, told, days):
    """What an agent's models cost, each kind at the price that the model has now."""
    from sample_prices import cost
    parts = {}
    if days == 0:
        # The whole history is made up as names with tokens, without the model unless the names are the models.
        for name, tokens in zip(names, sums):
            parts[name if pose["by"] == "model" else NAMES["model"][min(told[0][2]["model"], 4)]] = tokens
    else:
        for ago, _, places, tokens in told:
            if ago < days:
                part = parts.setdefault(NAMES["model"][places["model"]], dict.fromkeys(KINDS, 0))
                for kind, n in tokens.items():
                    part[kind] += n
    made, today = [], clock.now // 86_400
    if pose.get("gap") and days:
        # A model that nobody knows a price for.
        parts["gemini-flash-preview"] = parts.pop(NAMES["model"][4])
    for model, tokens in parts.items():
        out = [0] * 5
        # A sum of many requests, so none of them is large by itself.
        for i, kind in enumerate(("fresh", "cache_write", "output", "cache_read")):
            one = [0] * 4
            one[i] = 1
            parts_of_one = cost(model, today, one)
            out[i] += parts_of_one[i] * rounded(tokens[kind])
            out[4] += parts_of_one[4] * rounded(tokens[kind])
        made.append({"model": model, "from": today - max(days, 1) + 1, "to": today, "cost": dict(
            zip(("fresh", "cache_write", "output", "cache_read", "unpriced"), out))})
    return made


def sources(pose, clock, shown):
    wrongs = {p["id"]: p["error"] for p in shown if p["error"]}

    def source(id, name, ago, first_day, limits="official", sealed=0, here=True):
        here = here and not pose.get("nobody")
        return {
            "id": id, "name": name, "enabled": here and pose.get("off") != id, "found": here, "last_seen": clock.now - ago if here else None,
            "last_limits": clock.now - ago if here and limits == "official" else None, "last_tokens": None, "limits": limits, "tokens": "local" if here else "none",
            "error": wrongs.get(id, "It didn't answer within 20 seconds." if pose.get("wrong") == id else ""),
            "token_error": "2 of its files can't be read." if pose.get("unread") == id else "",
            "counted_at": clock.now - (86400 if pose.get("unread") == id else 3 * 3600),
            "first": clock.window(*first_day) if here else None, "left": 412 if here and pose.get("reading") else 0,
            "sealed": sealed, "has_key": False,
        }

    return [
        source("claude", "Claude", 240, (16, 9, 0, 6)),
        source("codex", "Codex", 40, (16, 9, 0, 2)),
        source("go", "OpenCode Go", 120, (16, 9, 0, 0)),
        source("agy", "Antigravity", 540, (16, 9, 0, 5), limits="none" if pose.get("asking") else "official", sealed=26),
        source("devin", "Devin", 900, (16, 9, 0, 6), limits="none", here=bool(pose.get("every"))),
        source("zcode", "ZCode", 300, (16, 7, 0, 7), here=bool(pose.get("every"))),
    ]


def sample_day(pose, around=None, with_tokens=False):
    """The whole day as one value. `around` is a time to lay it around, for an app that runs now."""
    pose = {"screen": "limits", "days": 7, "by": "agent", **pose}
    clock = Clock(around)
    started, is_reading = not pose.get("first"), pose.get("moment") == "reading"
    offset = datetime.datetime.fromtimestamp(clock.time(23)).astimezone().utcoffset()
    shown = [plan for plan in plans(pose, clock) if plan["id"] != pose.get("off")]
    if with_tokens:
        from sample_tokens import sample_tokens
        pose["tokens"] = sample_tokens(pose, clock.now, around is not None, shown)
        if is_reading:
            told = pose["tokens"]["ledger"]
            told["entries"] = [entry for entry in told["entries"] if entry[2] > told["today"] - 130]
    return {
        "at": clock.now, "offset": int(offset.total_seconds()), "open": "auto",
        "settings": {
            "alert_dry": True, "alert_near": True, "alert_back": True, "level": 80, "tray": "tight",
            "appearance": "auto", "amounts": pose.get("amounts", "auto"), "counts_by_itself": bool(pose.get("itself")), "setup": started,
            "check_every": pose.get("minutes", EVERY // 60), "plan_prices": plan_prices(pose, clock),
        },
        "sources": sources(pose, clock, shown),
        "now": {
            "at": clock.now, "setup": started, "asking": bool(pose.get("asking")),
            "counting": is_reading, "reading": {"done": 46, "whole": 100, "from": clock.now - 130 * 86400} if is_reading else None,
            "counted_at": None if pose.get("counted", 3 * 3600) is None else clock.now - pose.get("counted", 3 * 3600),
            "round_at": clock.now - ROUND,
            "next_at": clock.now + every(pose) - ROUND if every(pose) else None,
            "plans": shown,
        },
        "usage": usage(pose, clock),
        **{key: value for key, value in pose.items() if key not in DAY_ONLY},
    }


if __name__ == "__main__":
    # The pictures are the same on every Mac, wherever it is and whatever its clocks do in a year.
    os.environ["TZ"] = "UTC"
    time.tzset()
    print(json.dumps(sample_day(json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}, with_tokens=True)))
