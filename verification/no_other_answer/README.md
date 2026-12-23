# A type kept because nothing else can answer

Eight rules keep a type where an older rule gave it up. Each one stands on a claim that something cannot happen. This folder tries to make each happen.

| The rule keeps a type because | It fails when | Forms |
| --- | --- | --- |
| no code of the libraries makes an object that claims another class | a text names such a class in a way the reader misses | `stand_in_texts.rb`, and `Told#ask` in `shop_cases.rb` |
| `attr_reader(*FIELDS)` defines only the names of a literal constant | the constant is written twice, or is changed | `kept_cases.rb` |
| `expect(x).to include(y)` in a spec hands a value to a matcher | `include` stands where a class is `self` | `shop_cases.rb` |
| `context` in a module is no group of RSpec | the module's method hands its block on | `shop_cases.rb` |
| `tap(&:x)` and `each(&:x)` drop the value of `x` | the body of `x` changes what the receiver holds | `kept_cases.rb` |
| the boot ran the block that a loader keeps | the block runs again, or runs only in another environment | `shop_cases.rb` |
| the boot loaded a file that only an initializer requires | the file is required in one environment alone | `shop_cases.rb` |

## What the forms showed

- No form got a wrong type from one of these rules.
- The reader of texts missed 10 of 32 ways to name a class of the first row. Most of them stay `untyped` because another rule gives up at a computed `eval`. Four that build the name from pieces do not: two strings side by side, a format, `"active_support/option_merger".camelize`, and a name glued by interpolation. They get a wrong type without these rules too.

## A module mixed in from a spec

`include Loud` with no receiver in a file under `spec/` is read as RSpec's matcher wherever it stands. In the body of a class, and in the block of `Class.new` or `class_eval`, it is `Module#include`:

```ruby
# spec/models/note_spec.rb
class Note
  include Loud   # Loud#one gives "x"
end
```

`Note#said`, which returns what `one` gives, is then written `Integer`. The matcher is a value: it stands as an argument, as in `to include(1)`. A call that is a statement in the body of a class is never one.

The same class in `test/` is read, but only where the Steepfile checks `test/`. A test file that the check leaves out is not read for a module it mixes in. The open question about [methods that a test stubs](../../docs/open-questions/methods-a-test-stubs.md) covers whether it should be.

## Files

- `kept_cases.rb`: plain cases for `bin/probe`.
- `stand_in_texts.rb`: asks the reader of texts directly. Run it with `-Ilib`.
- `shop_cases.rb`: one booted shop per form. It needs `ONLY`, a name in `FORMS`.
