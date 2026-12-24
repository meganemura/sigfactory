# File names

The name of a stored file, `photo.blob.filename.to_s`.

## What the gem ships

The types are the ones the gem ships (`gives`).

- `filename` of a blob gives `::ActiveStorage::Filename`. The def makes a new one on every call, also where the column holds nothing.
- `sanitized`, `to_s`, `base`, and `extension_with_delimiter` of a `Filename` give a String, or raise where the name holds nil.

## What it stands on

- The marker lines of `stands_on` in the locked Active Storage: the methods above and `initialize`, which alone writes the text a name holds.
- `filenames_conformance.rb` asks names of its own for each text, and runs the def of `filename` on an object that holds a name.

## What Lean proves

`Filenames.lean` models `sanitized` for any three functions on texts.

- `text_is_a_string`: the call ends with a text or raises, never with nil.
- `agrees_sound`: the checker that `certify` asks about takes a run only where each call ended as the model says.
