"""A made-up history of more than a year for the Tokens page: sessions with their replies, and from them the four
answers that the page asks the server for."""
import datetime, functools

from sample_day import Clock, Dice
from sample_prices import cost

# Nobody knows a price for one of the models, as it happens.
# How many days ago each agent was first used, how often a day it is, how large its sessions are, and its models.
AGENTS = {
    "claude": (419, 1.9, 1.5, ("claude-opus-5-6", "claude-sonnet-5-6", "claude-haiku-5-5")),
    "codex": (330, 1.1, 1.15, ("gpt-5.6-sol", "gpt-5.6-luna")),
    "go": (201, 0.5, 0.8, ("glm-5.4", "kimi-k3")),
    "agy": (150, 0.5, 0.65, ("gemini-4-neon", "claude-sonnet-5-6", "gemini-flash-preview")),
}
MORE = {"devin": (60, 0.5, 0.9, ("swe-2",)), "zcode": (45, 0.6, 0.8, ("glm-5.4",))}
# How many days ago each project began and ended, and how much of the work it has.
PROJECTS = {
    "storefront": (419, 0, 10), "mobile-app": (300, 0, 7), "billing-api": (240, 0, 5), "scripts": (419, 0, 2),
    "docs-site": (400, 30, 3), "photo-import": (380, 230, 6), "infra": (190, 3, 2), "weather-widget": (120, 60, 4),
    "theme-kit": (90, 10, 2), "notes": (60, 0, 1),
}
LONG = "customer-storefront-checkout-experiments-2026"
KINDS = ("fresh", "cache_write", "output", "cache_read")
PAUSE, STEPS, WEEK_DAYS = 30 * 60, 60, 84


def pick(dice, weighted):
    roll = dice.roll() * sum(weight for _, weight in weighted)
    for what, weight in weighted:
        roll -= weight
        if roll < 0:
            return what
    return weighted[-1][0]


@functools.lru_cache(maxsize=4)
def replies(now, is_laid_around, has_every):
    """Every reply as (time, session, agent, project, model, tokens), in order. A session is a small number."""
    clock = Clock(now if is_laid_around else None)
    midnight, out, session = clock.time(23), [], 0
    for agent, (since, often, size, models) in {**AGENTS, **(MORE if has_every else {})}.items():
        # Each has dice of its own, so that a new one doesn't change the others.
        dice = Dice(1_000 + sum(map(ord, agent)) * 7)
        for ago in range(since, -1, -1):
            weekday = (datetime.date.fromtimestamp(clock.time(23 - ago)).weekday())
            # Quiet weekends, two holidays, and hardly a day off lately.
            busy = 1 if weekday < 5 else 0.3 if ago > 24 else 0.6
            if 96 <= ago <= 108 or 255 <= ago <= 262:
                busy = 0
            busy *= 0.6 + 0.8 * (1 - ago / 420)
            for _ in range(4):
                if dice.roll() > often * busy / 2.6 + (0.12 if ago <= 23 and busy else 0):
                    continue
                session += 1
                hour = pick(dice, [(8, 2), (9, 6), (10, 8), (11, 6), (13, 4), (14, 7), (15, 8), (16, 5), (20, 3), (21, 4), (22, 1)])
                at = clock.time(23 - ago, hour, int(dice.roll() * 60))
                project = "" if agent == "devin" else pick(
                    dice, [(name, w) for name, (began, ended, w) in PROJECTS.items() if began >= ago >= ended]
                )
                model = pick(dice, [(name, 1 / (i * 2.5 + 1)) for i, name in enumerate(models)])
                # Now and then someone lets the cache run cold.
                cached = 5 if dice.roll() < 0.08 else 40 + dice.roll() * 60
                for _ in range(3 + int(dice.roll() ** 2 * 26)):
                    n = size * (0.3 + dice.roll() * 1.4) * 14_000
                    used = models[0] if dice.roll() < 0.12 else model
                    tokens = (int(n * 0.8), int(n * 1.3), int(n * 0.6), int(n * cached * 0.35))
                    if ago == 0:
                        # What was up to now in the made-up day is up to now in a real one too.
                        start = midnight + (8 * 3600 if now - midnight > 12 * 3600 else 0)
                        when = start + (at - midnight - 8 * 3600) * (now - start) // (6 * 3600 + 20 * 60)
                    else:
                        when = at
                    if when <= now:
                        out.append((when, session, agent, project, used, tokens))
                    at += int(40 + dice.roll() ** 3 * 1_500) + (3_000 if dice.roll() < 0.04 else 0)
    out.sort()
    return out


def day_of(at):
    when = datetime.datetime.fromtimestamp(at)
    return (when.date() - datetime.date(1970, 1, 1)).days


def tokens_of(sums):
    return dict(zip(KINDS, sums))


def new(tokens):
    return sum(tokens[:3])


def add(sums, tokens):
    for i, n in enumerate(tokens):
        sums[i] += n


def held(told, only):
    """The replies that `only` leaves: an agent, a project and a model, each of them or None."""
    wanted = [(place, only.get(key)) for place, key in ((2, "agent"), (3, "project"), (4, "model"))]
    return [reply for reply in told if all(want is None or reply[place] == want for place, want in wanted)]


def ledger(told, now, start=0, step=10 ** 12):
    """An entry for what a session used on a day with a model, or in each `step` seconds of it."""
    sessions, models, entries = {}, {}, {}
    for at, session, agent, project, model, tokens in told:
        day = day_of(at)
        if day < start:
            continue
        place = sessions.setdefault(session, (len(sessions), agent, project))[0]
        entry = entries.setdefault((day, place, models.setdefault(model, len(models)), at // step), [at, at, [0] * 4, 0, [0] * 5])
        entry[1] = at
        entry[3] += 1
        add(entry[2], tokens)
        add(entry[4], cost(model, day, tokens))
    first = day_of(told[0][0]) if told else None
    return {
        "from": max(start, first or 0), "today": day_of(now), "first": first, "models": list(models),
        "sessions": [{"id": id, "agent": agent, "project": project} for id, (_, agent, project) in sessions.items()],
        "entries": [[place, model, day, a, b, *sums, n, *costs] for (day, place, model, _), (a, b, sums, n, costs) in sorted(entries.items())],
    }


def cut(told):
    """Sessions as blocks without long pauses, in the order that they began."""
    open_ones, out = {}, []
    for at, session, agent, project, model, tokens in told:
        block = open_ones.get(session)
        if not block or at - block["to"] > PAUSE:
            block = open_ones[session] = {
                "session": session, "agent": agent, "project": project, "from": at, "to": at, "sums": [0] * 4, "by": {}
            }
            out.append(block)
        block["to"] = at
        block["by"][model] = block["by"].get(model, 0) + new(tokens)
        add(block["sums"], tokens)
    return [
        {
            **{key: block[key] for key in ("session", "agent", "project", "from", "to")},
            "model": max(block["by"], key=block["by"].get), "others": len(block["by"]) - 1, "tokens": tokens_of(block["sums"]),
        } for block in out
    ]


def minutes(told, now, days):
    return ledger([reply for reply in told if day_of(reply[0]) in days], now, step=60)


def week(told, now, only):
    hours, reads, today = [0] * (7 * 24), [0] * (7 * 24), day_of(now)
    for at, *_, tokens in held(told, only):
        if day_of(at) > today - WEEK_DAYS:
            when = datetime.datetime.fromtimestamp(at)
            hours[when.weekday() * 24 + when.hour] += new(tokens)
            reads[when.weekday() * 24 + when.hour] += tokens[KINDS.index("cache_read")]
    return {"hours": hours, "reads": reads}


def shares(told, plans):
    out = []
    for plan in plans:
        for limit in plan["limits"]:
            start, end = limit["starts_at"], limit["resets_at"]
            if start is None or end is None or end <= start:
                continue
            is_mine = lambda model: not limit["pool"] or plan["id"] != "agy" or (limit["pool"] == "gemini") == model.startswith("gemini")
            inside = [r for r in told if r[2] == plan["id"] and start <= r[0] < end and is_mine(r[4])]
            projects = {}
            for at, _, _, project, _, tokens in inside:
                steps = projects.setdefault(project, [0] * STEPS)
                steps[(at - start) * STEPS // (end - start)] += new(tokens)
            whole = {}
            for block in cut(inside):
                one = whole.setdefault(block["session"], block)
                if one is not block:
                    one["to"] = block["to"]
                    for kind in KINDS:
                        one["tokens"][kind] += block["tokens"][kind]
            largest = max(whole.values(), key=lambda b: sum(b["tokens"][k] for k in KINDS[:3]), default=None)
            listed = [{"project": name, "sum": sum(steps), "steps": steps} for name, steps in projects.items()]
            listed.sort(key=lambda one: -one["sum"])
            out.append({"id": limit["id"], "from": start, "projects": listed, "largest": largest})
    return out


def sample_tokens(pose, now, is_laid_around, plans):
    """What a picture needs: all four answers, for what the pose says someone has chosen."""
    told = replies(now, is_laid_around, bool(pose.get("every")))
    if pose.get("off"):
        told = [reply for reply in told if reply[2] != pose["off"]]
    if pose.get("long"):
        told = [(*r[:3], LONG if r[3] == "storefront" else r[3], "Open models through a self-hosted gateway" if r[4] == "glm-5.4" else r[4], r[5]) for r in told]
    if pose.get("first") or pose.get("case") == "none":
        told = []
    if pose.get("reading"):
        told = told[-600:]
    page = dict(pose.get("tokens", {}))
    only = dict(name.split("=") for name in page.get("only", []))
    last = page.get("pick", [0, 0])
    chosen = [r for r in held(told, only) if last[1] <= day_of(now) - day_of(r[0]) <= last[0]]
    if page.get("session"):
        # The largest one of the days is the one that someone opens.
        sums = {}
        for r in chosen:
            sums[r[1]] = sums.get(r[1], 0) + new(r[5])
        page["session"] = max(sums, key=sums.get)
    # Every day that the page could want: before each period and before the chosen days, and these themselves.
    today = day_of(now)
    wanted = {today - ago for ago in (1, 7, 30, 365, last[0] + 1)} | {today - ago for ago in range(last[1], min(last[0], last[1] + 60) + 1)}
    if page.get("drag"):
        wanted |= {today - ago for ago in range(62)}
    return {**page, "ledger": ledger(told, now), "minutes": minutes(told, now, wanted), "week": week(told, now, only), "shares": shares(told, plans)}
