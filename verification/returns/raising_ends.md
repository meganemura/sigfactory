# Exits that raise

What a method gives when one of its exits is `raise` or `fail`.

```ruby
def owner_of(cart)
  if cart.owner
    cart.owner
  else
    raise ArgumentError, "a cart with no owner"
  end
end

def require_open(cart)
  raise ArgumentError if cart.closed?
end
```

Ruby's own `raise` never returns, so an exit that ends with it gives no value.
`owner_of` gives what its first arm gives, and `require_open` gives nil.

RBS writes this as `Kernel#raise: ... -> bot`, and the checker leaves the `bot` out when it joins the exits.
sigfactory holds a body untyped where a call in an exit is typed `bot`, since most calls so typed can still end: `loop` gives a value at a `break`.
`raise` and `fail` are the two calls for which that hold is not needed.

## The rule

An exit gives no value where all of these hold:

1. The checker resolved the call to `::Kernel#raise` or `::Kernel#fail`, by every declaration it lists for the call.
2. No file of the app, checked or not, defines a method named `raise` or `fail`: by a `def`, `define_method`, an attribute macro, an alias, a delegator, or a string of code, on any class, module, or object. The name alone decides. A definition in a subclass, in a class that includes the module, or behind a delegator answers a call that the checker names Kernel's, and no signature shows it.
3. No gem defines one on a class or module it did not make, such as `Object`, in the booted app. A class of a library with a `raise` of its own, as `Thread` has, the checker names itself.

Every other exit of the method still needs a type of its own, so the result is the union of the other exits.
A method in which every exit raises has no value to take a type from, and stays untyped.

## What it takes for granted

A definition whose name no text gives, such as `attr_accessor *NAMES`, is outside the rule, as it is for every type of a library's value.
Ruby's `raise` calls `exception` on what it is given. That method may leave by a `throw` or an exception of its own. It cannot make `raise` return.

## Cases

`test/probes/raising-ends/cases.rb` has the method under an `if`, a modifier, `||`, and a ternary, beside a `rescue`, a `rescue` modifier, and an `ensure` that returns.
Each of the others puts a `raise` of the project's own in the way: in the class, its superclass, a subclass, an included or a prepended module, a refinement, `Kernel`, `Object`, the top level, one object, a Struct member, and behind an alias, `attr_reader`, `define_method`, and `def_delegators`.

## What it gives

Results with a type, with types from bodies and templates on, and the lines that `sigfactory check` prints:

| | Before | After | Lines before | Lines after |
| --- | ---: | ---: | ---: | ---: |
| CodeTriage | 102 | 106 | 75 | 75 |
| Lobsters | 385 | 392 | 156 | 156 |
| Writebook | 167 | 179 | 41 | 41 |
| Campfire | 3 | 3 | 105 | 105 |
