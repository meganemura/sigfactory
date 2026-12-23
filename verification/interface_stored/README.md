# Parameters kept in an instance variable

`lib/sigfactory/stored.rb` builds the three rules below for every run that writes interfaces (`SIGFACTORY_INTERFACES=1`). `test/stored_test.rb` holds each case to what Ruby does.

`@user = user` ends the reading of a parameter today: what the class does with `@user` afterwards is not counted as something done with `user`.
Three rules read on. The first two need no new kind of statement. The third does, and [the goals](../../docs/goals.md#where-types-come-from) name it apart.

## How many there are

Open parameters that a body stores, or hands to a method that stores it, at de92b0507 with interfaces and the types of places on: CodeTriage 39, Campfire 54, Writebook 6, and Lobsters 13.
The numbers for each rule below are from a prototype that ran on the arguments of `Workspace#interfaces`, before any caller is asked, so they are ceilings.

Measured on whole apps before main moved to Steep 2.2, at be002da8 (Writebook at a581537d), with these rules and without them, beside `SIGFACTORY_INTERFACES=1` and `SIGFACTORY_HANDED_ON=1`:

| | A, what the body needs | B, any value | C, what the object needs | Lines of `check`, without and with |
| --- | ---: | ---: | ---: | ---: |
| Writebook | 0 | 0 | 0 | 40, 40 |
| CodeTriage | 7 | 3 | 2 | 73, 73 |
| Campfire | 2 | 1 | 10 | 130, 130 |

The lines are the same, but for the number that Steep gives a type variable in one warning of Campfire. No parameter lost what it had. On Writebook one `instance_variable_set` with a name that the code computes, in `SetBookLeaf`, may write every variable.

## What holds for all three: the variable is the parameter

`@x` is read as `x` only where all of these hold.

1. **One store.** `@x = x`, or `@x, @y = x, y` with as many values as names, is the only write of `@x` in every class that self may be: the class, those above and below it, and the modules they mix in. `x` holds the caller's value there. `||=`, `&&=`, `+=`, a `rescue => @x`, and an attribute writer are other writes.
2. **No write by name.** No text sets a variable of that name, or of a name it computes, on an object that may be one of these (`Outline.variable_sets`, as for the types of variables).
3. **A reader is Ruby's own.** `x` or `self.x` reads the variable where `attr_reader :x` makes the method and nothing else may answer the name: no class above or below, no module of the app, and no def on one object or in a block.
4. **No code runs between the store and the read.** A method other than `initialize` may run again on the same object before the first run reads the variable, and the variable then holds the value of the second call. Who may start it is no list that ends: a library runs `done=` for `assign_attributes(done: true)`, and `Job.perform_now` runs `perform` on an object. So a read of `@x` asks something of `x` only while nothing that ran since the store may be code of the app or of a library. Any call ends that, one on the value itself included, but for `nil?`, `!`, `equal?`, `is_a?`, and the like where the app gives the name no method of its own, and for Ruby's own reader (point 3). So do a constant, whose file may be loaded there, a block, a conversion, and a key of a hash that is no literal. A call on self is followed into its def, where the same holds from its first line on. A local that got the value before that keeps it. An `initialize` runs once, unless some text calls or names it, so its variables need none of this.

Points 1 and 2 are asked of the rules that decide the type of a variable. Each store gets a type that nothing else has, the type of the variable is decided from the writes as in every round, and the variable holds the parameter where that very type comes out. So a write that keeps a type away from a variable keeps the parameter away too.

## Rule A. One run stores the value and asks it

```ruby
class DocMailerMaker
  attr_accessor :subs                 # refused as it stands: point 1
  def initialize(subs)
    @subs = subs
    assign_docs
  end
  def assign_docs = subs.flat_map { ... }
end

def attach_avatar(user) = Import::Avatar.new(user).attach
```

The claim is the one that interfaces make today: every run of the method that ends without an exception calls `m` on the value.
The reading of `Needs` goes on through the variable:

1. After the store, on the ways where the store ran, a read of `@x` is a read of `x`.
2. A method that the run surely calls on self asks for what every run of it asks of `@x`. So each method of the class is read once more, with `@x` as a parameter that it does not name.
3. `C.new(x).m` asks for what every run of `m` asks of `@x`, where `C.new` is Ruby's own and every run of `initialize` that ends has stored `x`. Nothing else holds the new object between the two calls but `initialize` itself.

Every condition on bodies that may answer, on blocks, and on callers stands as it is. A mailer's action and a job's `perform` do not run at the call, as today (`later`).

The prototype gives 9 parameters more: 8 on CodeTriage and 1 on Lobsters. Six of the eight are one: `set_and_check_user(user)` stores the user and asks for its `email`, and five actions hand their user to it. Point 3 is not in that number. `DocMailerMaker#initialize` is, and point 1 takes it away again, since `attr_accessor` writes the variable too; it can stay where no text calls `subs=`.

## Rule B. No method of the class asks anything

```ruby
class GitBranchnameGenerator
  def initialize(username:) = @username = username
  def branchname = "#{@username}-update-docs"
end
```

`AnyValue` says of a parameter that no read of it asks for a method that some object lacks. Here a store counts as such a read where every read of `@x`, in every class that self may be and through every reader, is one of the forms that `AnyValue` lists. A public reader gives the value back, which is the caller's matter, as a result is.
It does not hold where something outside these texts reads the variables of the object: a controller or a mailer hands them to its views, and `instance_variable_get`, `instance_variables`, or `instance_values` by a text may read any.

By reading the list, about 9 parameters: `username`, `doc_path`, `line`, and the `name` and `text` of `Sound` among them.

Every read of a variable of that name, and every call of its reader on self, in any text of the app, has to stand in one of those methods, or in the body of another class's own def. One in a block, in a string of code, in a def on one object, in a module, or in a file outside the check that opens the class takes the variable out.

Four more things do:

- A method of the class that gives the value back, since what its caller does with the answer is not followed.
- A symbol or a string with the name of the variable or of its reader in a text that opens the class, as `delegate :title, to: :book` has.
- A method of the class that calls the reader on another object, which may be its own: `tap { |o| o.book.title }`.
- For a method that hands its own parameter to the object, a public reader: `new(x).book.title` asks. The parameter of `initialize` itself keeps `top` there.

## Rule C. The object asks, and no run of initialize does

```ruby
class EmailSettings
  def initialize(env) = @env = env
  def from_address = @env["MAILER_FROM_ADDRESS"].presence
end
```

`EmailSettings.new(nil)` raises nothing. `from_address` then raises on every run.
So the interface would not say "a value without `[]` never comes back from this call". It would say: **an object made with such a value has a public method that can never end.**
S is the union, over the public methods of the class, of what every run of each asks of `@x`. A call that a method makes on some ways only is not in it, so an object that is asked for more in one state than in another gets no wrong demand.

This is a weaker sentence than one about every run of the body that has the parameter. An object can be made and never used, and then the value that lacks S is there and the statement "every value there answers S" is false. That is why the goals name it apart. They allow it with these conditions:

1. It never gives a new line at a caller. A caller that passes a value that may lack a method of S takes the interface away, also where that value surely lacks it.
2. It is counted in a row of its own.
3. It holds no type of a place: `File.join(@base, "blob")` says nothing yet, since no rule here shows that the class does nothing else with the value.
4. Every run of `initialize` that ends keeps the value, and no class below has an `initialize` of its own that the checker may reach in its place. A public method that a class below answers itself asks only for what both ask, and one that a class below makes private is not among them.

What a class hands the variable on to is [an open question](../../docs/open-questions/stored-value-handed-on.md).

## Beside this

A [type parameter](../../docs/research/2026-12/23-rbs-forms.md) on the class, `class QrCodeLink[T]`, says that a public reader gives back what `new` took. It needs no demand on the callers, and it says nothing where the class has no public reader. It fits few of these parameters, and it can stand beside A and B.

## Where to attack

- A way to another write of `@x` between the store and the read that points 1, 2, and 4 let through: a library's class above that writes the same name, another thread, `dup`, `Marshal`.
- `C.new(x).m` where `initialize` ends without the store, or hands `self` to something that keeps it.
- A reader that a class below, or a module mixed into one object, replaces.
- Rule B: a read of the variables of an object that no text shows, such as `inspect`, `as_json`, `Marshal.dump`, or `==` of a library's class above.
- Rule C: a public method that no run can end for another reason, as `def apply = raise NotImplementedError`, asks for everything or nothing. It has to ask for nothing.
