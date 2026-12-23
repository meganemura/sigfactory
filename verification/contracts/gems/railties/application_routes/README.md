# Application routes

What `Rails.application.routes.url_helpers.order_path(order)` gives: a `String`, for each route helper of the application, and the same for its URLs.
`routes` gives a class that only the signatures know, `Sigfactory::ApplicationRoutes`, below `ActionDispatch::Routing::RouteSet`.
Its `url_helpers` gives `Sigfactory::ApplicationUrlHelpers`, which holds the names of the routes that the booted app drew, so a misspelled helper is refused.
The routes of an engine stay untyped, since they hold helpers of other names.

## What it stands on

- `Rails::Engine#routes` keeps one route set, which it makes itself.
- `RouteSet#url_helpers` keeps one module, which `generate_url_helpers` extends with the url helpers and the path helpers of the set.
- The booted app answers each helper with the def of one of those two modules, and `polymorphic_path` and `polymorphic_url` with a def of the file that makes the module.

## Why it is right

`ApplicationRoutes.lean` models a helper of a route and one that `direct` makes. `a_helper_gives_text` says that a helper which returns gives text, whatever the block of a direct helper gives, since `full_url_for` makes text of it or raises. `no_paths_no_path_helper` says why `url_helpers(false)` gets no type.

## Where the type goes

- A file of the app does more with `url_helpers` than call a helper on it or include it: it keeps the module, hands it on, or defines a method on it (`Sigfactory::UrlHelperUses`).
- A file of the app writes the variables that keep the set and the module, reads the set's own modules, or names another class for the set.
- A class of the app answers `routes` first.

## What it assumes

No code of the application puts another method in the module under a name that no file spells.
