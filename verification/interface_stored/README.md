# Parameters kept in an instance variable

A rule on paper, in addition to the one that gives a parameter an RBS interface of the methods its body surely calls on it.
That rule leaves out a parameter that the body stores first. Nothing in `lib/` writes these yet.

```ruby
def mention(comment, user)
  @comment = comment
  set_headers              # reads @comment.mailing_list_message_id
  mail(to: user.email)     # renders a template that reads @comment.comment
end
```

## How many there are

Parameters that are untyped with types from bodies on, at e8c48833, counted from the text:

| | four Rails applications | ten gems |
| --- | ---: | ---: |
| untyped parameters | 1,256 | 1,655 |
| stored in an instance variable somewhere in the body | 81 | 97 |
| part 1: one run of the method shows a need | at most 17 | at most 11 |
| part 2: the class only calls methods on the variable, in other methods | at most 13 | at most 40 |

The rest of the stored ones hand the variable on, test it, only answer it from a reader, or write it again elsewhere.
The counts are ceilings: no condition on callers is applied. Some parameters are in both parts.

## Part 1: one run shows the need

The claim is the same as for a parameter that is never stored: a run of the method asks the value for `m`.
A read of `x` that is the whole value of `@x = x` is allowed, and `m` is also needed where all of these hold.

1. **The store is sure.** Every run that ends without an exception reaches `@x = x`, and `x` is not written before it.
2. **The call is sure.** `@x.m(...)` comes after the store, and every run reaches it, by the same reading of conditions, loops, blocks, and exits as for `x.m(...)`.
3. **The call may sit in a method of the same object** that the body surely calls on self, or in one that such a method surely calls. Each has one body for every class that may be self: no subclass overrides it, and nothing else may answer in its place. A `return` in it ends that method alone; a `rescue` around the call of it ends the reading.
4. **The call may sit in the template** that a mailer's action renders by default, where the action surely calls `mail` with no block and none of `body:`, `template_name:`, `template_path:`, and every template that the facts give the action surely reaches the call.
5. **The variable still holds `x`.** Between the store and the call, nothing the run may reach writes `@x`: no write in the bodies read, and no call of a name for which a method of the application writes a variable of that name, through a writer, `instance_variable_set`, or a copy of variables too.

A variable that is also handed on or tested does not stop part 1. The type sits on the parameter alone, the variable keeps the type it has, and so no call on `@x` is checked against the interface.
The interface is then a part of what the value needs, never all of it.

Every condition on callers of the first rule applies as it stands.

## Part 2: the object shows the need

```ruby
class Import::Slack::People
  def initialize(import) = @import = import
  def finish = @import.progressed(1)
end
```

No run of `initialize` asks for `progressed`. `People.new(nil)` raises nothing until someone calls `finish`, and perhaps nobody does.
So the claim is weaker: **the methods of this object ask the value they keep for `m`.** It is true of the code and says nothing about one call of `new`.

1. The parameter is one of `initialize`, and its store is sure. Its only other reads are ones that the first rule allows.
2. That store is the only write of the variable for every class that may be self.
3. Every read of the variable is the receiver of a call that is not `&.`, or is put into a string. No reader hands it out. A method with a test of the variable itself (`if @x`, `@x.nil?`, `@x.respond_to?`) fails the parameter.
4. `S` is the methods called on the variable in all of them.
5. **It never makes a finding at a caller.** Where any caller that the checker read passes a type of which some arm lacks a method of S, the parameter stays untyped. A right caller costs nothing.

Condition 5 means that part 2 reports no mistake by itself. It documents the need and fills the slot.
Coverage therefore counts it in a row of its own ("kept"), not with the interfaces that a run stands behind, and the number without it is given too.

## What to attack

- Is a call of a mailer's action a run of its body? `ActionMailer::MessageDelivery` runs the action when the mail is delivered or read, so `Mailer.reset(nil)` with no delivery raises nothing. A callback that stops the action does the same. This holds for the first rule too: `mail(to: user.email)` is a direct call on the parameter. My proposal: for an action of a mailer, take the interface away at a caller that is surely wrong, as in condition 5 of part 2.
- The same for a job: `perform_later(nil)` runs `perform` elsewhere, or not at all.
- Condition 5 of part 1 asks by name. Which write of `@x` between the store and the call does it miss?
- Part 2 where a subclass has its own `initialize` and does not call `super`, or reads the variable in a method that the text of the parent does not show.
