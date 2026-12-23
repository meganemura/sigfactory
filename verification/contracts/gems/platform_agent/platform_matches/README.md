# Platform matches

What `match?` gives in a class below `PlatformAgent`: `def handheld? = match?(/iPhone/)`.

## What the gem ships

- `PlatformAgent#match?` gets `(untyped pattern) -> bool`.

What stays untyped: `user_agent` and what is read from it. A `UserAgent` answers the name of any product in `method_missing`, and the browser is nil where the agent names none, so a type there would refuse calls that work.

## What it stands on

- One body: `PlatformAgent#match?` is `user_agent_string.to_s.match?(pattern)`, which asks a String with every user agent and with none.
- `platform_matches_conformance.rb` runs on the archives and asks a class of its own about a phone, a desktop, and no user agent.

## What Lean proves

- `always_an_answer`: there is an answer with every user agent and with none.
- `no_agent_is_the_empty_text`: with none it is what the empty text gives.
- `agrees_sound`: the checker that `certify` asks about one run holds the three answers.

## What it assumes

- The user agent's `to_s` gives a String, as Ruby's own does.
