# Adding an agent

Springline reads two things about an agent: how much of its limits is used, and how many tokens its replies took.
Each agent has them in a form of its own, so each gets a plain reader of its own. All the rest follows from one
entry, and the compiler or a test tells you what is still missing.

## Before you begin

- **Find out what you may read.** Look at the terms of use of the agent and of its maker's service. If they don't
  allow asking for the limits from outside, leave the limits out. Tokens alone are useful too.
- **Never touch a sign-in.** Don't read, copy or move a file that holds a login, a token or a key, and don't call the
  maker's service with one. Ask the agent's own program instead, as `ask_codex` does: it uses its own login.
- **Leave the agent's settings alone.** Its page shows the lines that someone can add, and they add them.
- **Make up the test data.** Take the form of a real file or answer and invent every name, id, count and time.
  Nothing that a real agent wrote belongs in this repository.

## The steps

1. **Read its data.** `core/agents/` gets a file that turns its answer into a `Status` and its replies into `Usage`,
   with tests beside it. Every number goes through `core/bounds.blood`. A reply's `id` begins with the agent's own id
   and is the same each time the reply is read, or it would be counted twice.
   Then add each form of its data to `Form` in `core/agents/damaged_tests.blood`, where a test damages them by chance.
   The compiler asks for what a form needs, and a test for at least one form of every agent.
2. **Fetch its data.** `server/collect/` gets a file that knows where the agent's files are and how its program is
   asked. Copy the one that is most like it: `codex.blood` for log files with one JSON value on each line,
   `devin.blood` for a database, which `databases.blood` reads in parts and without leaving anything beside it. Wrap
   each column in its `whole` or `words`, so that a value of an odd type costs one row and never the rest.
   Look at how often the same reply is stored, whether the input includes the cache, whether the output includes
   reasoning, and what a reply that broke off looks like. Then count a private copy of your own data with a few lines
   of Python: both have to come to exactly the same.
3. **Give it an entry.** In `core/agent.blood` it goes to the end of `Agent` and into `Agent.facts`: its id, names,
   app, colour, how it can be asked, and what the first minute says about it. The id stands in people's data files, so choose it for good.
   Then look at the names that it gives its models. `core/prices.blood` needs those that it lacks, each with the page of
   the model's maker. If the agent adds endings of its own to a name, `PriceList.find` takes them off by a list.
   If its maker sells plans at a fixed price, add those to `core/plan_prices.blood`, with the page and the day.
4. **Run `blood check`** and answer each question. The compiler names every place where agents really differ: how it
   is asked and how often, how its lines are read, when its figures are old, and what its own page says.
5. **Run `blood test`.** "no agent lacks anything" says in plain words what the entry lacks or shares with another
   agent. A test in `core/wire_tests.blood` wants the new id written down.
6. **Add it to the made-up data:** a home folder with its files in `scripts/made_up.py`, what they should add up to in
   `scripts/check-live.py`, and a plan and a source in `scripts/sample_day.py`. The checks name it until it's there.
7. **Look at it.** Draw the pictures with `shots/shoot.sh` and go through all four looks, the panel and the smallest
   window. Then run `scripts/check-all.sh`.
8. **Tell people.** The table in the README says what leaves the Mac, and it names whose trademark the icon is.

An agent without limits gets no `in_menu_bar`. Limits then leaves it out, and its own page says that they aren't available.

Some limits only come with a key that someone saves. The entry then names it in `key`, with each site that gives out
such keys, and the agent stays unasked until there is one. A key only ever goes to the site that it was saved for,
also when that site refuses it. `ask_with_key` in `server/collect/with_key.blood` makes the request and keeps the key out of logs
and `ps`: use nothing else. Say on its page whose address it is and whether its maker documents it, and never look for
the key in the agent's own files. Test the answers against a stand-in, as in `zcode_tests.blood`.

A limit is only shown when its meaning is certain. With an item that nobody can explain, say that the form is new.

You don't have to touch the database, the menu bar choices, the switches or the chart. They go by the entry.

## How much room there is

Six agents fit everywhere. What a seventh needs:

- **A colour.** `app/palette.blood` has six, and so does the chart; the pebbles in `app/looks/companion/cosy.blood`
  have their own. Don't choose one by eye. Measure how far it is from each of the others, also as colour-blind people
  see them, in light, dark and Increase Contrast. Claude stays orange and Codex blue.
- **Space.** `python3 scripts/sample_day.py '{"every": true, "look": "air"}'` makes a day with every agent, and the
  picture tool draws it. Look at each look, its panel, and a window 720 points wide: no name or time may be cut off.
