# Security

Springline reads the files of your coding agents, keeps keys for two of them in Keychain and runs a small server that only
your own Mac can reach. A fault there matters, so please tell it.

## Telling a problem

Use **Report a vulnerability** under this repository's Security tab. Only the maintainer sees it. Please don't open a
public issue, and leave out real keys and prompts.

This is one person's spare-time project, so there is no promised time for an answer. Only the newest version is mended.

## What matters most

- Another program or a website that gets answers from the server on `127.0.0.1:4797` without its token.
- A key that ends up anywhere but Keychain and the site it is for: a log, the data file, the list of processes.
- A prompt, a reply or an email address that is kept.
- A file of an agent, or an answer from one, that makes Springline run something.
- Anything of an agent that is opened before the choice in the first minute.

## What is known

- Another program that runs as you can read `~/.springline`, the token in it included. macOS doesn't separate them.
- Blood is a young language, and its makers call its cryptography unaudited. So Springline doesn't use it for
  connections: what leaves the Mac with a key goes through macOS's own `curl`.
- The app is signed only for the Mac that builds it. There is no notarised download yet.
