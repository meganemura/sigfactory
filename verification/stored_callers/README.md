# A parameter kept in an instance variable

```ruby
def mention(comment, user)
  @comment = comment
  set_headers              # calls @comment.mailing_list_message_id
  mail(to: user.email)     # renders a template that calls @comment.body
end
```

A rule on paper gives `comment` an RBS interface of the methods that a run surely calls on the variable (part 1), or that the other methods of the object call on it (part 2).
A caller that passes a value without one of them is then a finding, if the interface may report. These scripts ask when the finding is false.

- `cases.rb`: 18 small classes in plain Ruby, each called with nil. One control raises, and 17 calls work.
- `mailers.rb`: 19 rows on a mailer's action and a job in Rails 8.1. Two controls raise, and 17 calls work.
- `shapes.rb`: 13 ways to call a constructor whose parameter has an interface. The check adds a finding at nine of them, the same with Steep and with scarp.

## What decides it

**1. A stored parameter reports nothing at a caller.** Part 2 already says so. Part 1 needs it too, since the text does not show that one run gets from the store to the call:

- The run ends first, or keeps the exception: `throw`, a `raise` that the caller expects, a `break` in the block that the method on self runs, a `rescue` or a returning `ensure` in that method.
- Another body answers for the method on self: a stub, or a class made while the app runs.
- A mailer's action runs when the mail is read or delivered, so `Notes.reset(nil)` alone works, and so does `deliver_later`. A `before_action` that answers and a `rescue_from` stop it as well. The same holds for `perform_later`, `discard_on`, and a `before_perform` that aborts.

The last point is about any parameter of a mailer's action or a job's `perform`, stored or not.

**2. Ask the check which callers it flags, not the calls.** A parameter that reports nothing loses its interface where a finding would stand. The list of calls does not show every such place: `super(nil)` in a subclass and `map(&People.method(:new))` are both flagged, and neither call shows an argument. So lay the interfaces, run the check once, and take away each one that a new line names. Where a new line names none, take away all that the file's calls reach. A parameter that is untyped again accepts every value, so one pass is enough.

**3. The need is true only where the variable has one store.** `yield self`, a stored block, another object that calls the writer, a hook that a library's `save` runs, and `super` into a library's class that uses the name each write the variable between the store and the call. None of these calls has the name of a method that writes it. One condition covers them: the store is the only write of the variable in every class that self may be, with no `attr_writer` or `attr_accessor` for it and no `instance_variable_set` of a name that the text does not give, and no class above it that is not the application's writes the name. A second run of the same method is a write as well, so nothing that the body calls may reach the method again.

**4. A method that rescues does not need.** `@import.title rescue "none"` takes any value. A call under a `rescue`, in a method that has one, or in one whose `ensure` returns, is not part of S.

**5. A template is the action's only where the library chooses it by the action's name.** Each of these renders another one, or none: a class default for `template_name`, `template_path`, or `body`; options from a hash; a `mail` of the application's own; an action that another action calls, since the name is the outer one; a subclass with a folder of its own; a view path that the action adds; a `mail` with a block before it. A helper may write the view's variable before the call. A list of these grows, so a first version does better without templates.

```bash
ruby verification/stored_callers/cases.rb [NAMES]
bin/rails runner <full path>/verification/stored_callers/mailers.rb
SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby verification/stored_callers/shapes.rb <a new folder>
```
