# A send whose name every shown caller writes

`def relay(target) = send(target, value)` calls a method by a name that the
send does not show. When every call of `relay` in the texts writes a symbol
there, a rule may take those symbols as all the names that the send calls, and
give the parameters of every other method a type again. That is right only when
nothing else calls `relay`. The cases here reach `relay` by a name that no text
writes and hand it the name of a private method.

| Form | What calls the relay | What a reader has to do |
| --- | --- | --- |
| an enumerator | `held.enum_for(name, memo)` | read `enum_for` and `to_enum` as sends |
| a send of a send | `held.public_send(kind, name, memo)`, `kind` being `:public_send` | a send of a computed name with n arguments may pass any count from 0 to n, since each send in between takes one |
| a delegator with another name | `def_delegator(:@held, name, :other)`, then `other(memo)` | a delegator that takes a computed name and gives another one leaves every method open |
| a delegate with a prefix | `delegate(*names, to: :held, prefix: :other)`, then `other_relay(memo)` | the same |
| a compiled string | `RubyVM::InstructionSequence.compile(code).eval` | read it as an `eval` of a string |
| an assertion | `assert_operator(held, name, memo)`: Minitest runs `o1.__send__(op, o2)` | read the source of the libraries that only the tests load too |
| a prefix of Active Model | `attribute_method_prefix "clear_"` calls `clear_attribute(name)` for each attribute | leave a relay open when a library may join its name |
| a controller | `send_action(name, memo)`: Action Pack writes `alias send_action send` | read the other names of `send` that the libraries define |

`shop_cases.rb` holds these eight, a control that must keep its type, and a
template from a string, which is read already. `direct_shop_cases.rb` holds
three of the forms with no relay: they reach the private method itself, so they
ask the rule that types a parameter from its shown callers, whatever is done
about relays. An enumerator and `send_action` call private methods too.

`values.rb` runs each form in a booted shop. Each gives `:odd` where the shown
caller passes `1`, and the controls give `1`.

A bundle may hold a library call that leaves every method with one parameter
open, as the matcher for operators of rspec-expectations does
(`built_in/operators.rb`). In such an app a relay of one argument settles
nothing and every form here reads `untyped` for that reason alone. So look at
the control first: when it has no type, the other rows say nothing.
