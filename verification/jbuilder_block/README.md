# What Jbuilder hands a block

Forms for a rule that types the block of `json.users(list) { |user| ... }` as an element of the list, and the block of `json.users { |json| ... }` as the builder.

- `ruby_forms.rb`: what jbuilder 2.13.0 hands the block in 20 calls, and what `json` is at the top of a template in 8 ways to render it.
- `checker/`, `run_checkers.sh`: the type Steep and scarp give the same block, with the declaration the rule would write. Each block calls a method its value does not have, so the finding names the type. A form with no line is untyped.

Where the two differ (Ruby 3.4.10, both checkers alike):

| Call | Run time | Checker |
| --- | --- | --- |
| `json.users(**hash) { \|x\| }`, the hash holds a key | the pair | the builder |
| `json.users(pairs) { \|x,\| }` | the first of the pair | the pair |
| `json.users(pairs) { _1; _2 }` | 1, 2 | the pair, nil |
| `json.users(pairs) { \|(a, b)\| }` | 1, 2 | the pair, nil |
