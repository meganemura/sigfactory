# Self in a view helper that a class may run too

A module that the views mix in, and a class of the app includes too, has methods that only a view can run:

```ruby
module OrdersHelper
  def order_badge(order) = tag.span(order.status)
end

class OrderReport
  include OrdersHelper
end
```

## What the code does now

`HelperSelf` takes self for the view alone where the texts name the method only as a call in a view.
A call by a name that no text shows may land on the class as well, and then self is a union of the view and the class, so `tag` is refused.
Some lines that have nothing to do with the class count as such a call.
One is `.process` on an object of a library in an initializer, which reads as a controller that runs any action.

## Why it is not repaired

Leaving out the receivers that seem to be no controller hid a true finding each time:

- a template in a string, and a `helper do` block, which run the method on a class the texts do not name there;
- a delegator, and a constant that holds the class under another name;
- a class of the app that runs an action under a `process` or an `action` of its own.

## What would settle it

A receiver is out of the question only where the booted app shows its constant to be a library's own, or a class of the app with a known superclass where no text defines the called name on it or above it.
Not measured: how many apps have such a line.
