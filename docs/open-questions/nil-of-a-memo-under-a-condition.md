# Should the check report a call on what a method keeps under a condition?

## What is unsure

```ruby
def current_customer
  @current_customer ||= Customer.find_by(id: session[:customer_id]) if session[:customer_id]
end
```

The type is `Customer | nil`, and the nil is true of the method.
Behind `before_action :require_login` the call `current_customer.orders` never meets it, and in an action with no login it raises.
[The goals](../goals.md) ask that every printed line be a real fault or a real gap in what the application states, and they also ask for no wrong line on right code.

## What the code does now

A value that is refused for that nil alone is not reported, wherever it went: `CLI#beyond_conditions`.
The rounds run once more with no type for such a method, and each type that they decide otherwise then stands on one, as that of `@customer = current_customer` does.
`check` reads those types without a nil (`Sigfactory::ConditionalNils`).
It also says all that it says under the decisions of the second run, so the type of such a method hides no line that `check` said before.
The second run takes as long as the first, and only an app with such a method pays for it, once after each change.
The files in `sig/sigfactory/` keep the nil.
A misspelled method stays reported, and so does a nil that has another cause, and that of a method whose type a person wrote.
`sigfactory check` counts what it left out, and `sigfactory assumed` lists each place. A call behind a test of the method is no such place.
A memo that a class keeps, as `def self.gateway` does, is read the same way.

A method with no condition, `@current_customer ||= Customer.find_by(...)`, is reported outside a guard as before.

## What was tried

Following the login from the callback to the action, and reporting the rest.
Three reviews in a row found ways past it, and each time a real nil went unreported in code whose type a person had written:
a sign-up that writes the variable with no key in the session, a callback that gets the controller as its parameter, a reader that takes the key out itself, and a public method that Rails runs after the action, by `after_action` or `helper_method`.
A list of what may change the session was not enough. What Rails may run, and when, has to be a list of what is known.

Leaving the nil out only at a call of the method and at a local was not enough either: ordinary code hands the value on, to `@customer`, a page, a mail, or an object, and was refused there.

Following the nil from place to place, by what the checker says once the first one is gone, was not enough either.
A reader of the same name in another class, and a hash that holds a nil of its own beside the value, lost a real line, and the default of a parameter kept a wrong one.

## Size

In an ordinary controller, helper, and pages of about 300 lines, 6 right calls were refused before this rule, and none after it.
Of 11 mistakes planted there, `check` finds 2 with the type and found none without it.
On Writebook, Campfire, CodeTriage, and Lobsters no type is gained or lost, and `check` says the same.

## What would settle it

A rule that reports the action with no login and stays silent behind one, with a list of the ways into an action that a review cannot get past.
