# A send of a name and nothing more

`send(name)` hands on no argument, and `instance_variable_get` asks for one, so such a send reads no variable by name. A rule stops counting it as a reader of every variable, which gives lists and hashes in variables their element types back.

`plain_cases.rb` runs 39 forms with `bin/probe`. The controls are typed where the send stands on self (`d0`, `d00`). No form is wrong: a method that gives the list out, a delegator, `method_missing`, Forwardable, a Struct's member, a block, the class side, and a constant all keep the variable untyped by the text that hands the list out, and not by the send. Where the send has a receiver, the controls are untyped as well, held by the rule on methods replaced by a computed name, so those forms show nothing about this one.
