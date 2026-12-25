# Variables whose writes wait for each other

`@copy = User.find(@user.id)` and `@user = @copy` read each other. The rule leaves a write out while the variable that it reads has no type, so the type of what comes in from outside can go round. A write that is left out for good would hide a class of value.

`random_cases.rb` puts classes together at random (`SEED`, `COUNT`): three variables that read each other by a copy, a condition, a method at one to three steps, a block, a list. Ruby runs each by many orders of calls, and each class of value that `@a` held is a case. Run with `bin/probe`. "no variable in the signatures" means untyped.

160 classes (seeds 1 to 7), run on main e489e9594: one is wrong, and it was wrong before the rule on waiting writes too (95143155f). `left_out_cases.rb` holds it made small, with Steep and scarp alike:

```ruby
def set = @a = "s"
def pick(one) = @a = (one ? @b : :x)
def keep = @b = (@b ? @a : 2)
```

`@a` is written `String | nil`. `pick(false)` gives `:x`, and `keep` then `pick(true)` gives 2. The write of `@b` waits for its own type and for `@a`, the write of `pick` waits for `@b`, and neither comes back, so all that stands beside the reads is lost. With a value for `@b` from any other write (`M`) the types are right. A write that still waits when the rounds end has to leave its variable open.
