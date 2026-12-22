# Invalid records

The record of an `ActiveRecord::RecordInvalid`, as `rescue ActiveRecord::RecordInvalid => error` reads it: `error.record.errors.full_messages`.

## What the gem ships

`record` gives an `ActiveRecord::Base`. The class of the model is not known at the rescue, so a method of one model stays refused there.

## Where it stays untyped

`raise ActiveRecord::RecordInvalid` makes an error with no record, and its `record` is nil.
So the type stands only where every file of the app and its tests names the class to rescue it or to ask for it (`rescue`, `rescue_from`, `is_a?`, `assert_raises`).
Any other place of the name keeps `record` untyped, also `raise ActiveRecord::RecordInvalid, story`, since the text does not say what `story` is.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: the error keeps what it is given, and each raise of the library's own gives it a record.
- `invalid_records_conformance.rb` raises the error each of those ways, on tables of its own in memory.

A gem that makes the error with no record is assumed away.

## What Lean proves

`InvalidRecords.lean` models the error's variable and the three raises.

- `raised_holds_a_record`: each of them gives an error with a record.
- `bare_holds_none`: an error made with nothing holds nil.
- `agrees_sound`: the checker that `certify` asks about takes only errors that held the object at fault, a record.
