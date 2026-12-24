# May an action be `-> void` where a gem could keep a controller and give it back under another name?

## What is unsure

`@stories.index(story)` in a template says nothing of the action `index`, unless `@stories` holds a controller.
The app's own code is read for each way to hand a controller on.
A gem is not: one that keeps the controller of a request and gives it to the app as `Desk.current` would bring it under a name that does not say so.

## What the code does now

`ControllerReach` (`lib/sigfactory/controller_reach.rb`) takes for granted that no gem does, and `sigfactory assumed` prints that.
Rails' own ways, such as `request.controller_instance` and a callback's parameter, are read and not taken for granted.

## Size

On 2026-12-23, the actions that stand on it: 25 methods of Lobsters, 5 of Writebook, 3 of CodeTriage.

## What would settle it

A reading of the loaded gems' code by the same rule, or a gem that hands a controller back so.
