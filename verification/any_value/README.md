# A parameter that takes any value

`AnyValue` (`lib/sigfactory/any_value.rb`) marks a parameter whose body asks nothing of the value. No type is written for it: the mark says that `untyped` is all there is to say, so a wrong mark hides a parameter that could still get a type.

`forms.rb` writes 134 methods of one parameter, runs each in Ruby with ten values (a plain Object, nil, true, an Integer, a Float, a String, a Symbol, an Array, a Hash, and a class), and compares what Ruby says with the mark.

```bash
SIGFACTORY=<checkout> ALL=1 bundle exec ruby -W0 verification/any_value/forms.rb FOLDER
```

FOLDER is a new folder, for a plain project, or a booted copy of the shop, for Active Support's methods such as `try`.

- `right`: marked, and no value raises.
- `WRONG`: marked, and some value raises.
- `missed`: not marked, and no value raises.
- `fine`: not marked, and some value raises.

## What the first head gave

On 0fe43818a, with scarp:

| folder | right | WRONG | missed | fine |
| --- | --- | --- | --- | --- |
| plain project | 37 | 29 | 31 | 37 |
| booted shop | 39 | 36 | 29 | 30 |

The WRONG rows have three causes.

1. **A method that every object has, called with arguments that only some take.** `x.to_s(16)`, `x.to_s(:db)`, `x.inspect(1)`, `x.nil?(1)`, `x.hash(1)`, `x.freeze(1)`, `x.is_a?("String")`. An Integer takes `to_s(16)`, and an Object does not.
   Condition: an answer counts only where the call's arguments fit the method as Object, or Active Support, defines it: none for `to_s`, `inspect`, `nil?`, `hash`, `object_id`, `frozen?`, `itself`, `freeze`, `!`, `blank?`, `present?`, and `presence`.
2. **A `try` whose answer is used.** `x.try(:upcase).size` raises for an Integer, since `try` gives nil there. The answer of `try` is the value of a method of `x`, or nil, so it says as much of `x` as a direct call does.
   Condition: `try` counts as an answer only where its own value is dropped, tested, or the receiver of `&.`. Elsewhere the read asks for the method.
3. **A body that refuses values itself.** `raise ArgumentError if x.nil?`, `case x when String … else raise end`, `x || raise`, `throw` or `exit` under a test of `x`, and a call of a method of the app that does one of these. Every read is of a listed form, and yet some values never get through, so a class, a union, or "not nil" can be written there.
   Condition: a body with a `raise`, `fail`, `throw`, `exit`, or `abort` that some way reaches is not marked, and neither is a parameter handed to such a method.

Four rows are weaker, since only the text of the value decides: `Integer(x.to_s)`, `{ … }.fetch(x.to_s)`, `Object.const_get(x.to_s)`, and `public_send(x.to_s)`. A type cannot say which text is right, so the mark may stay.
## After the fix

On 3ae117879 the three causes are gone, in the plain project and in the booted shop alike: of the 134 first bodies, 36 right, 62 fine, 32 missed, and 4 WRONG, which are the four weaker rows. The three `try` forms that drop, test, or print the answer are marked, and those with an argument or a block are not.

21 more bodies ask for a refusal in another form. `Kernel.raise`, `raise` in a block, a lambda, or an `ensure`, a `case … in` with no `else`, and a refusal by a method of another object are seen. Ten are marked though nil or every value but a String raises: `send(:raise)`, `send(:refuse)`, `method(:refuse).call`, and calls that raise for a reason of their own under a test of `x` (`nil.nowhere if x.nil?`, `Integer("a") if x.nil?`, `{ a: 1 }.fetch(:b) if x.nil?`). No body can be shown never to raise, so the mark says that the body asks nothing of the value that some object lacks, and not that no value raises.

## `top` for such a parameter

de92b0507 writes `top` for a marked parameter. `top` holds every value, so the type cannot be wrong. What can go wrong is at the callers: a body that calls something on the value needs a second overload, `{ (?) -> ::Sigfactory::for_the_body_alone }`, ahead of the one with `top`, and a checker may read a caller's block, splat, or answer in another way with two overloads than with one.

`callers.rb` holds 28 bodies whose parameter takes any value, 26 forms of a call, and three values each: 1,941 calls that Ruby runs, and six kinds of mistakes for each body. It runs `sigfactory check` with the switch off and on.

- With scarp and with Steep, in six groups of forms (`FORMS=`): no new line and no line gone. 26 of the 28 bodies have `top` in five of the groups. The two that never have it are defined again below with `super`.
- With 165 mistakes among the callers: 113 are reported before and after.

It holds since a parameter goes back to `untyped` where a caller reads otherwise. That is also what the second overload costs. A call that a checker refuses anyway, for too many arguments or a name its answer lacks, takes `top` from the body it calls, and so do three right forms: a splat (16 of the 28 bodies keep `top`), `&:name` or `&run` (9), and `&nil` (10). A body that calls nothing on the value has one overload, and keeps `top` with every caller.
