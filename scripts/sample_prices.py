"""What made-up tokens cost, at the prices of the app's own table, so that a picture agrees with what it tells."""
import datetime, functools, pathlib, re

TABLE = pathlib.Path(__file__).resolve().parent.parent / "core" / "prices.blood"


@functools.lru_cache(maxsize=1)
def prices():
    """Each model's prices as (first day, size, fresh, cache read, cache write, output), in dollars for a million."""
    out = {}
    for line in re.search(r'r#"\n(.*?)"#', TABLE.read_text(), re.S)[1].splitlines():
        if not line.strip() or line.startswith("="):
            continue
        names, start, over, fresh, read, write, _, output, *_ = [part.strip() for part in line.split("|")]
        day = (datetime.date.fromisoformat(start) - datetime.date(1970, 1, 1)).days if start else 0
        price = (day, int(over or 0), float(fresh), float(read or fresh), float(write or fresh), float(output))
        for name in names.split():
            out.setdefault(name, []).append(price)
    return out


def cost(model, day, tokens):
    """Billionths of a dollar for (fresh, cache write, output, cache read), and how many tokens have no price."""
    known, size = prices().get(model), tokens[0] + tokens[1] + tokens[3]
    if not known:
        return [0, 0, 0, 0, sum(tokens)]
    first = max((p[0] for p in known if p[0] <= day), default=min(p[0] for p in known))
    _, _, fresh, read, write, output = max(p for p in known if p[0] == first and p[1] < max(size, 1))
    return [round(n * rate * 1_000) for n, rate in zip(tokens, (fresh, write, output, read))] + [0]
