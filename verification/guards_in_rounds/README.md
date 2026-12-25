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
