# Guards read while the rounds run

The rule under review reads what a guard proves about an instance variable, `return 0 unless @top` or a `before_action` that stops the request, and lets types stand on it. Before, only `check` read the guards, to leave findings out. The forms ask whether the variable can be empty at a read that the rule calls guarded. Ruby 3.4.10; read at bd187e16d and at its parent fbd13962c with scarp.

`plain_cases.rb` runs with `bin/probe`. `controller_shop_cases.rb` lays one controller a form over the Shop; `../views_and_cycles/truth.rb` gives Ruby's values.

| What empties the variable, or runs the read again | At bd187e16d |
|---|---|
| a write or a call on self between the guard and the read; a kept block, a lambda, a list or a Hash of blocks, `block.yield`, `block[]`, `method_missing`, a copy hook; `while`, `for`, `retry`, `redo` | right, with the nil |
| a computed send, a computed variable name, `instance_eval` | untyped |
| the second turn of a block or of `loop` | **wrong**: no nil |
| a read in `ensure`, after the body emptied it | **wrong** |
| a read in a block that runs later | **wrong** |
| a method made by `define_method(:tick) { drop }` | **wrong** |

The parent keeps the nil in each of the wrong rows.

| How an action runs with no value | At bd187e16d |
|---|---|
| a call from another action, a block of `rescue_from`, a rescue in the callback, `respond_to` with another format, `render_to_string`, a lambda, a read in a stream | right or untyped |
| the action under a second name (`alias_method`, `alias`, `define_method` with the old body) that `only:` does not cover | **wrong** |
| `rescue_from ArgumentError, with: :show`, and a `process_action` that calls the action | **wrong** |
| callbacks taken away after the boot: `skip_before_action` in a method, `reset_callbacks`, a class made below the controller | **wrong** |
| a callback under a condition of the class body | **wrong** |

`missing` and `fresh` are no ways in: Ruby never reaches the read there. `responded`, `set` and `basic` do not let the request go on either.

## At 6b883e282

The rule was mended in five steps, and each step ran all plain forms again. Controllers are left out while types are made, since the booted app does not show the ways that run an action past its callbacks. A block starts without the guard where it may run later, or again after it emptied the variable. A call on self counts as one that empties when any def that may stand on an object of the class does so.

| Forms | At 6b883e282 |
|---|---|
| all of the tables above, plain and in controllers | right, with the nil, or untyped |
| lists that are read later (`l1` to `l4`), blocks that a class of the app keeps under a name such as `each` (`k1` to `k4`), fibers, threads, enumerators (`f1` to `f3`) | the same |
| Ruby calls the emptying method by itself: a splat, `===`, `to_s` in a text, `coerce`, a sort, `dup` (`n1` to `n28`) | the same |
| a def on one object, in a method, in a block, or in a class with no name (`m3` to `m7`, `s1` to `s8`, `x19`, `x20`, `x32`, `x36` to `x43`) | the same |
| another def of the name: in a class below another name for the class, below an expression, in the class opened by another name, or under a condition (`x1` to `x35`) | the same |

`m2` says HOLE and is none: its class stands in the expression that runs and in no text. The controls `a1` and `n13` keep the type without nil.

`kept_blocks_shop_cases.rb` asks for blocks that Rails keeps (`format.json`) or runs for each element (`create` with a list), one form a run.
