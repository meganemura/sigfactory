# Can a controller's class that a text looks up by a computed name render a page?

## What is unsure

A page reads the instance variables of its controller, and a template's `@book` takes the type that the controller's callback or action writes before the page runs.
`BooksController.render(:show)` in a job runs the page with neither, so `@book` is nil there.
A text can do the same with nothing that names a controller: `page.render(name)`, where `page` holds `"#{kind}_controller".camelize.constantize`, which another file put there.

`render(value)` is also what a Markdown renderer and a component are asked, and those run no page of the application.
Writebook has four such calls, and each would take the type of every variable of every page.

## What the code does now

`OutsideRenders` counts a render on another receiver where the words of the receiver, or of the def around a local, name a controller, a mailer, Action View, `self.class`, `constantize`, or `const_get`.
Every other receiver counts too as soon as one text hands on a controller's class, its renderer, or an object of it: as an argument, in a list, in a constant, in a variable, or as the value of a method.
A class that a text looks up by a computed name and hands on to another file is not seen.

## Size

At 2026-12-24, Writebook, CodeTriage, and Lobsters have five renders on such a receiver, all in Writebook and all of a Markdown renderer.
None of the three hands a controller's class on, and none loses a type to the rule.
Counting each `constantize` as a controller's class would take the four typed variables of Writebook's pages.

## What would settle it

The receiver's type from the checker, where it has one that is no controller, or a rule that follows what `constantize` gives to where it is kept.
