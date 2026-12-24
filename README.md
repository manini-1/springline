# Headroom

What is left on every AI plan, and where your tokens go. A Mac app with its own local server,
written in [Blood](https://github.com/anomalyco/blood). It sends nothing anywhere: no analytics, no
tracking, and no account.

- `core/` holds what every part shares: the parsers for each agent, the forecast and every sentence.
- `server/` is `headroom`, the server and the command line. It listens on 127.0.0.1:4777 only.
- `fixtures/` holds answers in the form that each agent gives them. Every name, id, count and time is made up.

```sh
blood check && blood test
blood build headroom.main -o build/headroom
scripts/check-live.py build/headroom      # runs the binary against a made-up home folder
```

Blood is pinned in `workspace.blood`. Its language still changes, so move the pin on purpose.

## What leaves this Mac

One request, and only if you save an OpenCode Go key: `curl` asks OpenCode for that plan's limits.
Codex is asked through its own local server, with its own login.

## What is kept

Counts, times, model names and folder names, in `~/.headroom/headroom.db`. Prompts, replies and
email addresses are dropped on arrival. The OpenCode Go key is in Keychain.
