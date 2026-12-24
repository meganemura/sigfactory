# A render that a class of the app writes

`lib/sigfactory/own_renders.rb` leaves `Name.new(...).render` out of the renders that may run a page of a controller, where the app's class `Name` writes `render` itself. `forms.rb` holds ways in which the call reaches a controller's `render` all the same. `run.rb` asks the rule and runs each form.

```
CHECKOUT=<a checkout of sigfactory> bundle exec ruby run.rb
```

At 811a65155 the causes are these, in the order of how likely an app holds them:

1. `render` is private or protected (`private` above the def, `private def render`), and `method_missing` sends the call on. `private :render` is held.
2. The class's own defs change what the object answers: `extend` or `singleton_class` in `initialize`, `self.class.prepend`, or `self` handed to code whose text the app does not hold.
3. The path before the last name is not compared: `Library::Label.new` counts as the app's `Label`. A bare `Label` in a class below a library's class may also be a constant of that class.
4. A lookup by a name that the text computes, a subclass that calls `superclass`, `new` defined under a computed name, a constant whose value is a def, and a text that `eval` reads from a file.

A render that the class's own body runs on the controller counts by itself, so those forms hold.
