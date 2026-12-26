# Controller helpers

What a controller's `helpers` gives, on the class (`CardsController.helpers`) and on an object: the view class that sigfactory writes for the controller, `Sigfactory::Views::CardsController`, which holds the controller's helpers.

## What it stands on

- `ActionController::Helpers#helpers` keeps the controller's `view_context`, an object of the class that `view_context_class` makes with the class's routes and helpers.
- `ActionController::Helpers::ClassMethods#helpers` keeps an empty `ActionView::Base` that the class's helpers module extends.
- The view of a class has no controller, so its `controller` and `request` are nil, and a route helper or a method of `helper_method` raises there. A view's `controller` and `request` are untyped.

## Which controllers

The booted app names a controller only where these hold (`Reflect::ControllerHelpers`):

- The class and each class below it answer `helpers`, `view_context`, `view_context_class`, and `_helpers` with Rails' own defs.
- No class below it mixes a helper into its views that answers a name of this controller's views. A def of the controller runs on objects of the classes below too, where `helpers` gives the view of that class.

## Why it is right

`ControllerHelpers.lean` models a view as a list of helper modules, the nearest first. `a_class_below_answers_alike` says that a name answers with the same body in the views of a class below, for every list of modules that passes the question above, and `without_the_gate_they_may_differ` shows that the question is needed.

## Where the type goes

A file of the app defines one of these methods, names a variable that keeps the view, or calls `helper` on a class it writes out.
