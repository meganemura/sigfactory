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
2. The call is on self, in a def that stands in the body of a class, and every class above that class is known: one the texts or the booted app hold, or one a signature declares. Or it is in a def of a class's or a module's own, `def self.find` or a def in `class << self`.
3. No file of the app, checked or not, gives the name to anything: by a `def`, an alias, a delegator, or a string of code, on any class, module, or object, or by a symbol, a string, or a key of a hash that spells it, whatever takes it. `config_accessor :raise` spells it, and so do `{ fail: 1 }`, `Tally.reader = :raise`, `:"ra\x69se"`, and `"ra" "ise"`. A literal with a computed part spells each name that its other parts fit, as `"#{start}ise"` does, where those parts hold a letter. So does a text put together, as `"ra" + "ise"`, where the parts that the text shows hold two letters in a row. A string that may be code is read as a text of its own, however deep it stands and whatever takes it, so `class_eval "config_accessor :raise"` spells the name. The one exception is a setting of Rails that has `:raise` for one of its words, below.
4. No gem defines one on a class or a module it did not make, such as `Object`, or on a module, in the booted app.

Each name is asked about apart: an app that spells `fail` keeps the rule for `raise`.

Condition 2 is there since Ruby has two more methods of the name, and both can return.
`Thread#raise` gives nil on a thread that has ended.
`Fiber#raise` gives what the fiber yields next.
In the body of a class the checker reads the superclass and names those itself.
In a module, in `Object`, and in `Kernel` self is any object that holds the module, which the checker takes for a plain object. So a def there stays untyped.
A class whose superclass is an expression, as `DelegateClass(Thread)`, is not known either.
An `OpenStruct` answers any key it was given, and a key may be `raise`, so a class below it is left out too.
Where the booted app holds the class, Ruby said what its superclass is.
Any other class, as in a gem or in a file the boot does not load, has the superclass that the texts give, and they have to agree:

- No text assigns a constant of the class's name, or of a name above it. `Q = Thread` and then `class Q` opens a Thread, and `Worker = Thread` inside a module stands ahead of a `class Worker` at the top. A string that reads as code counts for each constant in it. Where a text, or a string that may be code, names `const_set`, or runs code that is no literal, no such class is settled, since the name it gives need not show.
- Each place that writes a superclass for the name writes the one found.
- No other class of the superclass's name is within reach: none in the texts, and none in a signature where a name around the class inherits from outside the texts.

These ask for the last name of a constant alone, so two classes of one name in two modules can keep each other's methods untyped.
A module that nobody describes takes out the class that mixes it in, and every class above that one.
Rails' own `ActionText::Encryption`, which `ActiveRecord::Base` prepends, is such a module: in an app that loads Action Text, a def of a model's objects stays untyped, and one of the model's own, as `def self.find_open!`, gets its type.

Condition 3 asks for the name alone, and not for the object that holds the method. A definition in a subclass, in a class that includes the module, or behind a delegator answers a call that the checker names Kernel's, and no signature shows it. A list of the calls that make a method from a name is never whole, so whatever takes the name counts.

A new Rails app writes `config.active_support.disallowed_deprecation = :raise` in two files. Rails compares the value of that setting and makes no method from it.
Four settings are read so: `active_support.deprecation`, `active_support.disallowed_deprecation`, `action_controller.action_on_unpermitted_parameters`, and `active_record.action_on_strict_loading_violation`.
The write has to stand in the block of `Rails.application.configure` or in the body of a class that inherits from `Rails::Application`, as a statement whose value nothing takes.
And no text of the app may define `application`, `config`, `configure`, or a name of the setting, give the name `Rails` to anything but Rails itself, or read the setting back.

Every other exit of the method still needs a type of its own, so the result is the union of the other exits.
A method in which every exit raises has no value to take a type from, and stays untyped.

## What it takes for granted

A definition whose name no text spells, such as `attr_accessor *NAMES` or `"ra" + "ise"`, is outside the rule, as it is for every type of a library's value.
So is a module of a library that has a `raise` of its own, that no signature and no booted app describes, and that a call mixes into one object.
Ruby's `raise` calls `exception` on what it is given. That method may leave by a `throw` or an exception of its own. It cannot make `raise` return.

## Cases

`test/probes/raising-ends/cases.rb` has the method under an `if`, a modifier, `||`, and a ternary, beside a `rescue`, a `rescue` modifier, and an `ensure` that returns.
Each of the others puts a `raise` of the project's own in the way: in the class, its superclass, a subclass, an included or a prepended module, a refinement, `Kernel`, `Object`, the top level, one object, a Struct member, and behind an alias, `attr_reader`, `define_method`, and `def_delegators`.
`test/probes/raising-ends/self_cases.rb` asks whose `raise` it is: a Thread, a Fiber, a delegator, and an OpenStruct, each reached from a class, a module, `Object`, and `Kernel`, and a name that a macro, a list, or a writer spells.
It also has classes whose superclass is not the one a reader of the text would take: a constant that holds a Thread, a class made in two places, a nested or an inherited class ahead of one at the top, and `const_set`.

## What it gives

Results with a type, with types from bodies and templates on, and the lines that `sigfactory check` prints:

| | Before | After | Lines before | Lines after |
| --- | ---: | ---: | ---: | ---: |
| CodeTriage | 103 | 104 | 75 | 75 |
| Lobsters | 388 | 394 | 155 | 155 |
| Writebook | 168 | 173 | 41 | 41 |
| Campfire | 3 | 3 | 104 | 104 |

The same rule with no condition 2 gave 11 more: seven in Writebook, three in CodeTriage, and one in Lobsters.
They are defs of modules, among them one with `extend self`, and defs of models under `ActionText::Encryption`.
To give them their types, the booted app would have to say which of its classes and modules hold a `raise` that is not Kernel's.
