# Form attributes

What the reader of an attribute gives in a class with no table that declares it with `ActiveModel::Attributes`, as a form object does: `attribute :quantity, :integer`.

## What it gives

The reader gives nil or a value of one class, whatever the object was given and however often its changes were applied.

| Type | The class |
| --- | --- |
| `:integer`, `:big_integer` | `Integer` |
| `:float` | `Float` |
| `:decimal` | `BigDecimal`, or `Integer` with a scale of 0 or less |
| `:boolean` | `TrueClass` or `FalseClass` |
| `:string`, `:immutable_string` | `String` |

Dates, times, and binaries are not here: their cast hands back a value it does not know.

## What the gem ships

The contract writes no signature. It ships as `forwards "ActiveModel::Attributes#attribute"`: a generated reader passes its name to that method and returns what it gives. The gem types the readers and writers of a form class only where the app holds the reviewed bodies of every method of `by:`, and only where the app turns the types on (`Sigfactory.active_model_type_attributes`). Elsewhere `sigfactory untyped` gives the reason for each attribute.

## What it stands on

- The marker lines of `stands_on` in the locked activemodel: every body between the reader and the class. They are how an object starts, copies, and freezes its set of values, how the set reads and writes one, how an attribute casts, and the cast and the serialization of each type.
- What the booted app holds, which the gem asks (`lib/sigfactory/forms.rb`): the reader reads its own attribute, and the type object is of exactly one of the classes above with no method of its own.
- `form_attributes_conformance.rb` runs on the locked archives of Active Model. It writes 28 values to an attribute of each type, reads each one, a copy, and a frozen object, applies the changes as Dirty does, reads again, and hands over the classes it saw.

## What it assumes

Whatever reaches `new`, `assign_attributes`, `attributes=`, or a writer converts as Ruby's own classes do: its `to_i` gives an `Integer`, its `to_f` a `Float`, its `to_d` a `BigDecimal`, and its `to_s` a `String`. The gem gives the writer a type, so the checker refuses a value whose type says otherwise. A value with no type passes.

## What Lean proves

- `cast_fits`: for every type, the cast of a value that converts as Ruby's own classes do is nil or the type's class.
- `every_read_fits`: the same holds after any list of writes and applied changes.
- `a_conversion_can_break_it`: an object whose `to_i` gives a String is read as that String, which is why the contract assumes the conversions.
- `a_write_is_of_one_name`: a write of one attribute leaves every other as it was.
- `agrees_sound`: the checker that `certify` asks about one run holds each class that the conformance saw to the type.
