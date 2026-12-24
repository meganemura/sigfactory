# Small contracts: a record's state, a request's verbs, `presence`, `in?`

`shop_cases.rb` holds 51 forms for the contracts on `research/state-of-a-record`, one booted shop a form (`ONLY` names it).
Rails gave the value of each form in a runner.
The first 12 ran in the shop on f65197707. The others have a value and no judgment here.

`bool` is written, and Rails gives another value:

| Form | Value |
| --- | --- |
| `new_record?` asked in `initialize` before `super` | nil |
| `new_record?` in a model whose `initialize` has no `super`, and in a class below it | nil |
| `previously_persisted?` in a model, or a class below it, with a `destroyed?` of its own | what that `destroyed?` gives |
| `new_record?` and `destroyed?` after `becomes`, from a model with a question of its own | what that question gives |

The causes are two.
A writer that the app's class replaces never sets the variable, so the type needs that no class of the app defines one of the reviewed writers without `super`, or asks before it.
A body that calls `new_record?` or `destroyed?` on self gives what the object's class answers, so those names belong to the calls of the contract.
An accessor of the variable (`attr_accessor :destroyed`) keeps the question untyped, as it should.
