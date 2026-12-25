# Names that a nested group of RSpec answers

The rule reads a call in an example, or in a method of a group, as the `let` of the same name, and gives it the type of the block of that `let`. The forms ask what else may answer the name: a nested group, a shared group, a module from the configuration, a hook, or RSpec's own code written again.

`forms.rb` holds 68 forms, `let_forms.rb` 20 more that write `let` again, and `run.rb` runs them.

At fbd8d4db8 five forms are wrong. Each types `::String` where RSpec passes an Integer:

| Form | How `let` changes |
|---|---|
| `zm` | `MemoizedHelpers::ClassMethods.prepend(Module.new { def let ... })` |
| `ya` | that module opened again with a `def let` |
| `yd` | a module with a `def let` ahead of ExampleGroup's singleton class |
| `yg` | `config.extend` of a module with a `def let` |
| `ye` | `MemoizedHelpers::ThreadsafeMemoized.prepend` with its own `fetch_or_store` |

The guard asks only for calls that define a method by name, so a `def` passes it.

At 2775a438d a definition of `let` and its kin counts however it is written, and none of the 20 forms nor `zm` is wrong. Right groups keep `::String`, and a nested `let` still gives a union (`ak`, `an`, `ao`). The rest of the 68 did not run again there: the change only closes the rule in more texts.
