# May a method that keeps a value under a condition have a type?

## What is unsure

```ruby
def current_customer
  @current_customer ||= Customer.find_by(id: session[:customer_id]) if session[:customer_id]
end
```

The type `Customer | nil` is true of this method, and the rule that finds it is not the hard part.
The nil is: behind `before_action :require_login` the call `current_customer.orders` never meets it, and in an action with no login it raises.
[The goals](../goals.md) ask that every printed line be a real fault or a real gap in what the application states, so `check` has to tell the two apart, or say nothing of the nil without saying something wrong elsewhere.

## What the code does now

The method and its variable stay `untyped`, since `MemoEnds` reads only a memo that ends a body with no condition.
So `check` says nothing of any call on `current_customer`, a misspelled one included.
A method with no condition, `@current_customer ||= Customer.find_by(...)`, has a type, and `check` reports its nil outside a guard.

## What was tried

The type itself: a body counts where every way through the conditions at its end gives a memo, a plain write of the variable, or nil, and each `return` gives nil.
Seven reviews found no wrong type in it.
Each of these ways to treat the nil in `check` was held back by a review:

- Follow the login from the callback to the action, and report the rest. A sign-up that writes the variable with no key in the session, a callback that gets the controller as its parameter, a reader that takes the key out itself, and a method that `after_action` runs each hid a real nil.
- Leave the nil out at a call of the method and at a local alone. Ordinary code hands the value on, to `@customer`, a page, a mail, or an object, and was refused there.
- Follow the nil from place to place, by what the checker says once the first one is gone. A reader of the same name in another class and a hash with a nil of its own lost a real line.
- Run the rounds a second time without the rule, let `check` read each type that came out otherwise without its nil, and keep every line of the second run. No line was lost any more, but the checker then follows another program than the one that runs:

```ruby
unless (customer = current_customer)
  logger.info("no customer: #{customer.inspect}") # refused: bot has no inspect
end

viewer = current_customer || Visitor.new
viewer.email # Visitor has no email: a real fault, left out as if it were the nil

viewer = @member || Visitor.new
viewer.badge # the calls for a rename tool name Member#badge alone
```

## Size

In an ordinary controller, helper, and pages of about 300 lines, 6 right calls are refused when the type comes with no rule for its nil.
Of 11 mistakes planted there, `check` finds 2 with the type and none today.
On Writebook, Campfire, CodeTriage, and Lobsters no type was gained or lost, and `check` said the same.

## What would settle it

A rule that never gives the checker a type narrower than the truth.
It would read the types as written, and leave out a refusal only where the refused type holds a nil that comes from such a method and the rest of that type answers the call.
A line that only another reading gives would never be printed, and `templates` and `checked` would read the signatures as written.
This was not built.
