# What a body asks of a parameter, beside its runs

`Needs` reads a method's body and says which methods a run surely calls on a parameter, and which of them come before any other call ("first").
A caller that passes a value without a need is then a finding, so a need that one good run skips is a false finding.

`runs.rb` makes small bodies from Ruby's syntax at random, asks `Needs`, and runs each 24 times for a plain value, for nil, and for false.
The value answers every name and records the calls on it.
The syntax is all of Prism's node types that a method's body may hold, less literals and the parts that only read a constant or a global.

On its first head the bodies below broke a claim. With them left out (`KNOWN`), 94,021 bodies in four seeds broke none, about 11,000 of each 23,500 with a need.
A later head reads all of them as the runs do. Without `KNOWN`, 7 seeds of 24,000 leave one kind: `return x&.a if x.b; raise "no"` marks `a` as first. A way that ends with `raise` still has to take "first" away from what the other ways ask after they part.

## A need that a good run skips

| Body | Why |
|---|---|
| `/#{x.title}/o` | the text is made once in the life of the process |
| `begin; …; break if y; end while x.title` | the body runs before the test, and may leave |
| `if (y)..(x.title)` | a flip-flop reads its right side only after the left one held |
| `@a ||= x.title`, and `&&=`, `@@a`, `$a` | the value is read only where the variable is empty |
| `keep = x; wipe = -> { x = 7 }; x = keep; wipe.call; x.title` | a block written earlier writes the name that got the parameter back. So does `define_method`. |
| `END { x.title }` | it runs when the process ends |
| `binding.local_variable_set(:x, 7)`, `eval("x = 7")` | the text shows no write; the caller of `Needs` has to ask for these |

## A "first" that something else comes before

| Body | What comes first |
|---|---|
| `raise ArgumentError if y; x.title` | the way that raises drops out where the ways meet, and takes its "not first" with it. This is ordinary code: a caller that expects the error may pass nil. |
| `"#@log"; x.title`, `[*@list]`, `{ **@options }`, `@from..@to` | a conversion, which has no call in the text |
| `defined?(log.level); x.title` | `log` is called |
| `class << self; check; end; x.title` | the body of the class runs here |
| `y = x; y += log` | `log` is read before `+` is sent |

A `throw` in a method that the body calls, and a `break` in the block that a `yield` runs, end the body without an exception too.
There the need holds only by "first", so a need without it may never report by itself.

## One rule in place of the rows

Both tables come from a default that takes an unknown node as harmless.
Turned round, the reader names the nodes it knows and takes the rest as one that may not run and may call anything.
These went through the default, and held in every run: arrays, hashes without `**`, strings and symbols with a text put in, arguments, parentheses, statements, reads of locals, instance variables, and constants, a plain write of an instance variable, literals, and the parts of a `case` or a `rescue`.
For "first", a node keeps it only if it is a literal, a read or a write of a variable, or one of the branches that `Needs` follows, and a way that raises ends it for the others.
For the write by an earlier block, a name that any block, lambda, or `define_method` in the def writes never holds the parameter.

## Blocks that run once

`ONCE=1` adds `tap`, `then`, `synchronize`, and `transaction` to the bodies, and a raise of `ActiveRecord::Rollback` in a transaction's text. On 6baa3534a one cause breaks a claim: the raise leaves every block and lambda up to the transaction, and `Needs` ends the nearest block alone. `KNOWN=rollback_in_a_block,rollback_in_a_lambda` leaves these bodies out, and then none of 126,000 bodies (seeds 51 to 54 and 62 to 64) breaks one.

```bash
SIGFACTORY=<checkout> ruby verification/needs_runs/runs.rb 24000 1
ONCE=1 SIGFACTORY=<checkout> ruby verification/needs_runs/runs.rb 18000 61
KNOWN=raise,do_while,once,flip_flop_node SIGFACTORY=<checkout> ruby verification/needs_runs/runs.rb 24000 1
```

A seed with 24,000 bodies takes about 45 seconds. A kind that the compiler of Ruby 3.4 refuses is left out.
