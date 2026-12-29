# Contributing

Thank you for looking. A clear report of what is wrong helps as much as code.

**Something is wrong?** Open an issue and say what you saw and what you expected, with the versions of macOS and of the
agent. Please leave out prompts, project names, keys and your own numbers. A picture of the app shows your projects'
names, so cover them.

**A security problem?** Please don't open an issue. [SECURITY.md](SECURITY.md) says how to tell it.

**An idea?** Open an issue before you write much code, so that nobody works for nothing.

## Changing the code

1. Read [docs/developing.md](docs/developing.md). `AGENTS.md` lists what is easy to get wrong here, for people and for
   coding agents.
2. Keep a change small, and moves apart from changes in behaviour.
3. Add a test that fails without your change.
4. Run `scripts/check-all.sh` before you send it. If pictures change on purpose, say which and why.

## What a change must keep

- **Never touch a sign-in.** No reading, copying or moving of an agent's login, and no calls with it.
- **Nothing leaves the Mac** but the questions that the README names. No analytics, not even friendly ones.
- **Made-up data only** in tests, fixtures and pictures. Nothing that a real agent wrote belongs in this repository.
- **No logos.** The agents' icons come from the apps on each Mac.
- **No guessed numbers.** A price needs the maker's own page as its source, and a model without one has no price.
- **Cheap at rest.** With the window closed the app draws nothing.

By sending a change you agree that it is under the [MIT License](LICENSE), like the rest.
