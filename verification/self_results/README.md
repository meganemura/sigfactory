# `-> self` for a method that returns its own object

The rule under test: a method whose every exit is its own object (`self`, `tap { ... }`, a call on self of such a method) gets the result type `self`. It is not built. What `self` says is read by each caller anew, as "the object you called this on", so two questions decide it: does the checker read it so everywhere, and does sigfactory write it only where the called object is the one that comes back.

## The checker reads it right but for one case

`callers.rb` gives 47 ways to call such a method to both checkers and to Ruby: a class below, `map(&:go)`, operators, `for`, a tuple or a list that holds self, a block with another self. 40 get a type, each holds the value, and Steep and scarp agree.

The one case is **a value of type `self` in a block with another self**. The checkers keep the word and read it again inside the block:

```ruby
def on(klass)
  me = self
  klass.define_method(:zed) { me.zed }       # Type `self` does not have method `zed`
  Other.new.instance_eval { me }             # typed Other, and it is the Q
end
```

It needs no new rule to go wrong. `right_code.rb` has 16 such lines in an instance method and in a class method: 26 of the 32 are refused by both checkers though each of them runs. `captured_self.rb` has the cases where a written type is wrong: 8 of 12. With `-> self` written for more methods, `me = go` joins `me = self`.

1. **A local, a block's parameter, or a list with the type `self` that is read in a block takes the class in place of the word.** `me` is a `Q` there. A note on the local (`@type var me: ::Q`) says so to both checkers. In a module the note names the module and the self types it declares.

## Where the called object is another one

2. **Every place that writes a result under another owner goes through one function**, which puts the class of the method's owner in place of `self`, or leaves the copy untyped. `copies.rb` has the four that write it wrong today for a method that returns `[self]`, which gets `::Array[self]`:

   | The copy | `self` there | Ruby gives |
   |---|---|---|
   | a model's class method on its relations | the relation | the class |
   | `delegate :me, to: :held` | the one that delegates | the target |
   | the class method that `CurrentAttributes` makes | the class | the instance |
   | `helper_method` | the view | the controller |

   The class of a model's method is `singleton(::Order)` for `def self.made = self`.
3. **An exit in a block counts by where it stands and not by its text.** `Other.new.run { return go }` and `{ return me }` end the def as `return self` does there. Both checkers print the type of each as `self`, the def's own.
4. A method of a class of Ruby's own that the app reopens keeps no type, as today. `class Array; def filled(x) = push(x); end` returns its own object, and `["a"].filled(0)` would be an `Array[String]` with a number in it: `self` carries the type arguments, the tuple, or the literal of the caller.
5. An exit that a library method types as `self` is an object of the same class. Of 174 methods of Ruby's own classes with `self` in their RBS, called on an object of a class below, one gives another class: `String#unicode_normalize` gives a String. (`Numeric#-@` and `abs2` give what `coerce` makes.)

An alias, `extend`, `module_function`, a def in `class << self`, and a family whose members all return self need no condition.
