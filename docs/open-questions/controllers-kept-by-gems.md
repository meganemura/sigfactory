# May an action be `-> void`, or a call be left out of its rename, where a gem could keep a controller and give it back under another name?

## What is unsure

`@stories.index(story)` in a template says nothing of the action `index`, unless `@stories` holds a controller.
The app's own code is read for each way to hand a controller on.
A gem is not: one that keeps the controller of a request and gives it to the app as `Desk.current` would bring it under a name that does not say so.

## What the code does now

`ControllerReach` (`lib/sigfactory/controller_reach.rb`) takes for granted that no gem does, and `sigfactory assumed` prints that.
Rails' own ways, such as `request.controller_instance` and a callback's parameter, are read and not taken for granted.

`sigfactory templates` and `sigfactory checked` list, on the same ground, the calls that reach no controller (`apart` in `templates.json`, `Workspace#apart_calls`), so a rename of a controller's method may leave them as they are.
That is a wider use of the premise: a wrong `-> void` gives a line of the checker, and a wrong rename gives a call that fails when it runs.
So the list carries the premise with it, and tydy prints it as an assumption for each such call, refuses it with `--strict`, and never calls the write proven.
The goal of renaming 90% of the free names does not count these renames (`renamable_on_gems`).

## Size

On 2026-12-23, the actions that stand on it: 25 methods of Lobsters, 5 of Writebook, 3 of CodeTriage.
On 2026-12-24, of 24 methods of controllers in the three apps whose rename only such calls block, 19 stand on it.
On 2026-12-31, a scan of 6,124 Ruby files of installed gems found `controller_instance` in 5 files and `action_controller.instance` in 1 file, all inside Rails itself (0 in non-Rails gems).

## What would settle it

A reading of the loaded gems' code by the same rule, or a gem that hands a controller back so.
