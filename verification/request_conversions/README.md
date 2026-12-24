# Conversions of a request's value, kept keys, and locals that are called

Forms run against a branch that gives `params[:page].to_i` a type, lets a hash of the app keep a parameter as a key, takes `attr_reader :owner` for its variable, and lets `hook.call` on a local leave a tested variable alone where no block of the texts writes it.
Ruby judged each form first.

| File | What it asks | Result on the branch |
|---|---|---|
| `own_conversions.rb` | 32 ways, beside a control, to give `to_i` or `to_s` another method | 8 wrong, three causes |
| `shop_cases.rb` | 12 of them, and a `params` that is no request's, in the booted shop | `missing`, `hash_text`, `far_name` give a type that nil breaks |
| `kept_keys.rb` | 56 lines beside a write that keeps a key | 9 give the key back and are not seen |
| `kept_keys_in_a_shop.rb` | the type written for five of them | the key of `attr_reader`, `instance_variable_get`, and `instance_values` gets `_Needs_to_s` while a page calls `code` on it |
| `called_locals.rb` | six locals that clear a tested variable by `call`, on the branch and on its base | four real failures that the base names and the branch does not |
| `reader_names.rb` | 24 objects, most with another `owner` than the reader's | 9 wrong, by the names that the older rule for a `def` misses too |
| `plain_cases.rb` | the results of the same locals in a plain project | no wrong type |

## Causes

1. **`method_missing` on a class that has no `to_i`.** Array, `true`, Parameters, and an uploaded file raise for `to_i`. With a `method_missing` of the app's on one of them, on `Object`, or in a module they mix in, the call gives what that method gives. Ask the same question for `method_missing`.
2. **`Hash#to_s`.** `Parameters#to_s` hands on to the hash that it holds. Ask for `to_s` of `Hash` and `ActiveSupport::HashWithIndifferentAccess` too.
3. **A name of another file** (`Names::ALL.each { |name| Array.define_method(name) { nil } }`). The stated premise on a library's values covers a hidden name. Still, the text shows a computed name defined on Array, and a symbol `:to_i` stands in another text.
4. **A hash read from outside.** `attr_reader :rates` lets `book.rates.keys` give the keys back, and so do `delegate :each_key, to: :@rates`, `instance_variable_get`, `instance_values`, and `eval`. `any?` with an argument asks the argument about each pair.
5. **A local that holds no block of a class that writes.** `Clearer.new(self)` answers `call`, and a block may hold the object under another name: `desk = self; -> { desk.clear }`, `-> { Clearer.new(self).call }`, or a block that another class made for it. All four hand `self` on as a value. Where a text of the class does that, a call on a local has to end the test, as before.

A class with its own `hash` closes every kept key. The shop has one, so `kept_keys_in_a_shop.rb` takes that line out first.

## The next head

The three causes above are closed there: `kept_keys.rb` has no wrong line, `own_conversions.rb` has the name of another file alone, and `called_locals.rb` names the four failures again.
Two notes stay:

- `called_locals.rb`, form "an object given from outside": code outside of the class hands the object to a `Clearer`, whose `call` reaches the write through a method of its own (`def call = run`). The base names the failure and the branch does not. Following the names that a `def call` calls on self closes it.
- `rounds_that_grow.rb`: the rounds go on past their limit while no type is lost and fewer rows have none. A row that goes away counts as growth, so three rounds that each drop one row and bring another would go on for ever. No app showed it. Asking that more rows have a type than before bounds the rounds by the number of rows.
