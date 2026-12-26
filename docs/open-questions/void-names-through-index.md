# Is the value of an action read where an object's own `[]` sends the name it is given?

## What is unsure

`-> void` says that no call by name reads the value.
A symbol of an action's name counts as such a call where the app hands it to a method that sends it on, as `keep(:show)` with `def keep(name) = page.public_send(name)`.
The same can be written with an operator:

```ruby
class Reader
  def [](name) = @page.public_send(name)
end

reader[:show]
```

Every `params[:show]` and `row[:index]` on a value with no type looks the same.

## What the code does now

`VoidResults#computed_in` (`lib/sigfactory/void_results.rb`) follows such a method only where its name is a word, so the action is written `-> void`.
No wrong type and no line of the check follows, since `public_send` of a computed name gives `untyped`, and `void` refuses nothing there.
Only the sentence "no call by name reads it" is untrue.

## Size

Not measured apart from the other rules: with `[]` followed and nothing else changed, some actions of Lobsters lose `void`, though none of its objects has such a `[]` on a page.

## What would settle it

The receiver's class at each `[]`, once it is known: then only an object of a class with such a `[]` counts.
An application that reads an action this way would settle it the other way.
