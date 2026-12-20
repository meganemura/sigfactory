# Delivered arguments

`deliver_later` hands the delivery job the mailer, the action, and the
arguments of the class call. The job calls the class method again with
the arguments Active Job gives back, and that call runs the instance
action (the mailer actions contract). The conformance sends one value
of each class through a job kept as JSON and records the class the
action got.

The gem counts a class call of an action as a call of the action only
where Reflect says the mailer's delivery job is Action Mailer's own, the
app registers no Global ID locator, and every Active Job serializer is
Active Job's own. A parameter keeps its type only when each class of it
is nil, true, false, Integer, Float, Symbol, String, or a model whose
class method find is not the app's own. A String of another class, such
as a safe buffer, comes back as a String, so a type that names it stays
untyped.

## What Lean proves

`DeliveredArguments.lean` models `serialize_argument` and
`deserialize_argument` over the classes the contract tells apart.

- `carried_comes_back`: each value of a carried class comes back as itself.
- `a_string_of_another_class_comes_back_as_string`: the one class the
  contract does not carry comes back as a String.
- `agrees_sound`: the checker that `certify` asks about one run holds
  the classes the conformance saw to the model.
