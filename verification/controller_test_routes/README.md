# The route helpers of a controller test

A test below `ActionController::TestCase` answers `shelf_path(3)` through `method_missing` of `RoutingAssertions`: where the test has a `@controller`, and its `@routes` name the helper, it sends the name to the controller with `public_send`. No signature says so, and the check refuses each such call today. A rule that declares the helpers for such a test takes those findings away. `ways.rb` runs 42 tests on Rails 8.1.4.1 and says what each call gave: 9 give a text, 23 raise, and 10 give another value.

An integration test hands a name to its session, which holds every helper that Rails makes. A controller test does not, so the declarations of the one are too wide for the other.

## What the declaration stands on

Each condition is asked of what decides it.

1. **The name is one of a named route.** `polymorphic_path` and `main_app` raise `NoMethodError` in a controller test, since the route set does not name them. So the test gets the path and url helpers of the routes, and not the polymorphic and mounted ones.
2. **Nothing above the test answers the name first.** `method_missing` runs last. A `def shelf_path` in `ActiveSupport::TestCase` comes before it, and so does a module that a test helper mixes in there. The declaration stands on the test, so it would come ahead of that def and say another type. It leaves out each name that a def above the test gives, and a `method_missing` above the test takes all of them away.
3. **The controller answers it as Rails wrote it.** The booted app says so, per helper: the method is public and its owner is the module of the app's routes. A private def raises, and an override may give another class.
4. **The controller is there, and is the one the rule read.** The callback `setup_controller_request_and_response` makes it.
   - A controller with an `initialize` of its own, or of a module or a class of the app above it, may raise there, and Rails then leaves nil. The booted app says who owns `initialize`, so this needs no assumption.
   - `tests` in a module that the test includes, a `setup` in `ActionController::TestCase` itself, and `instance_variable_set(:@controller, ...)` in a class that is given the test all change it. So the names `@controller`, `controller_class`, `_controller_class`, and `tests` are asked in the code of every class and module above the test, a library's test helper too, and the spelled `"@controller"` in every text.
5. **The call comes after the callback.** `def before_setup` that does not begin with `super`, `setup(prepend: true)`, `skip_callback`, and a def named `setup_controller_request_and_response` take the helpers away.
6. **The routes are the ones the booted app gave.** `with_routing` on the class or in a test, and `Rails.application.routes.draw` in a test, put other names in their place. A test that calls either gets no helpers, and one in a shared helper takes them from each test that can call it.
7. **Each class below the test holds the same.** It inherits the declaration. A class below with `tests BareController` has another controller, and a class below a test that has no `tests` looks for a controller by its own name and finds none.

A missing part of a path is no concern of the declaration. `shelf_path` with no id raises before a request and gives `/shelves/1` after one, in a controller test as in an integration test, and the helpers take any arguments.

## Which conditions the type stands on

A call that raises gives no value, so `String` is not wrong there: the check only no longer reports it. The 10 rows with another value are the ones where a wrong type, and a false finding from it, can come.
In nine of them something other than the module of the routes answers the name or stands in for a missing method: a def in the controller, above the test, at the top of a file, or on the test object, a `let`, or a `method_missing`. In two of these the test got another controller through an accessor or a computed name. The tenth is a local variable, which is no call.

So one condition settles the type, whatever controller stands in `@controller`:

> For the name of the helper, the booted app holds no method of that name outside the modules of the routes, no text defines or spells the name as a method's (a def, a symbol, or a string), and no class of the app below `ActionController::Metal` or above the test has a `method_missing`.

Conditions 4 to 7 then say which calls surely answer. Where one of them reads too little, the check loses a true finding and writes no wrong type.

## The same in an integration test today

Condition 2 is open for the integration tests that have the helpers now. With `Sigfactory.check_tests = true`, a `def card_path(name) = Pathname.new("test/cards").join(name)` in `ActiveSupport::TestCase` gives a `Pathname`, and the check refuses `card_path("a").exist?`, since the test says `String`. That is a wrong type and a false finding. Condition 6 is open there too: after `Rails.application.routes.draw` in a test, `order_path(3)` raises.

```bash
BUNDLE_GEMFILE=<an app with Rails 8.1>/Gemfile bundle exec ruby verification/controller_test_routes/ways.rb [NAMES]
```

## The owner of a method with a helper's name

The rule as built takes a helper away when a text defines a method of its name, unless that method has an owner that is no test and no controller: a class of the app with no superclass, a record, a struct. `owners.rb` puts such a def in 48 places, each with a route of its own, runs a controller test in Rails 8.1, and holds the class of what the call gave against the declaration.

```bash
SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby verification/controller_test_routes/owners.rb FOLDER [NAMES]
```

In 7 places the helper is declared as `String` and the call gives an Integer, for two reasons. 21 lose the helper rightly, 7 keep it rightly, and 6 lose it though the call gives the path. The other 7 (`extend` or `instance_eval(&block)` on the test itself, a def under a computed name) take every helper away, so run them in a group of their own.

1. **The owner's name, and each name above it, is given by `class` alone.** With `Above = ActiveSupport::TestCase`, the body `class Above ... end` opens the test class. `Object.const_set(:Above, ActiveSupport::TestCase)` and `Up = ::Tested` inside a class do the same.
2. **A def with a block between it and the class body has no known owner**, unless the call that takes the block is one the rule reads, as `Class.new` or `class_eval` on a constant. `def self.give = proc { def shelf_path = 1 }` gives the method to whoever runs the block.
