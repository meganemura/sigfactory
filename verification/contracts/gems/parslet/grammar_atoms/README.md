# Grammar atoms

What the words of a Parslet grammar give, as in `rule(:tag) { str("tag:") >> match("[a-z]").repeat(1).as(:tag) }`.

## What the gem ships

| Method | Gives |
|---|---|
| `str`, `any` | `::Parslet::Atoms::Str`, `::Parslet::Atoms::Re` |
| `match` with a String | `::Parslet::Atoms::Re` |
| `match` with no argument | `::Parslet::DelayedMatchConstructor`, whose `[]` gives `::Parslet::Atoms::Re` |
| `repeat`, `maybe` | `::Parslet::Atoms::Repetition` |
| `>>`, `\|` | `::Parslet::Atoms::Sequence`, `::Parslet::Atoms::Alternative` |
| `absent?`, `present?` | `::Parslet::Atoms::Lookahead` |
| `as`, `capture`, `ignore` | `::Parslet::Atoms::Named`, `::Parslet::Atoms::Capture`, `::Parslet::Atoms::Ignored` |

What stays untyped: `match` with a value of no known type, since nil gives the other object, a call on the module itself such as `Parslet.str`, and the method that `rule` defines.

## What it stands on

- Each body is one `new` of one class, or two for `match`.
- `Sequence#>>` and `Alternative#|` end in `self.class.new`, so a class below keeps its class.
- `grammar_atoms_conformance.rb` runs on the archives and calls each word on a text, a sequence, an alternative, and a class of its own below the last two.

## What Lean proves

- `one_class`: a word gives one class on every atom, the redefined `>>` and `|` included.
- `words_ignore_the_atom`: so what it gives says nothing of what it was called on.
- `agrees_sound`: the checker that `certify` asks about one run holds each class to the model.

## What it assumes

- No file of the application gives a class of `Parslet::Atoms` a `new` of its own.
