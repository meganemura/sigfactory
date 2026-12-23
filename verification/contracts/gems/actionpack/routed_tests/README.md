# Routed tests

How a test of Rails answers the app's route helpers: `shelf_path(3)` in an integration test, a system test, or a test of a controller.

## What it gives

- An integration test hands a name it does not define to its integration session (`method_missing`), which `integration_session` makes once with `create_session(app)`. The session's class includes the url helpers and the mounted helpers of the app's routes.
- A system test hands such a name to its `url_helpers` object (`method_missing`), which includes the url helpers and the mounted helpers of the routes of `ActionDispatch.test_app`.
- A class that includes the integration runner, as rspec-rails's request group does, has the same `method_missing` and session.
- A test below `ActionController::TestCase` hands a name to its controller (`method_missing` of `RoutingAssertions`), where the test has a controller and its routes name the helper. It answers the named routes alone: `polymorphic_path` and `main_app` raise there.
- The gem then gives the route helpers to each direct subclass of `ActionDispatch::IntegrationTest` and `ActionDispatch::SystemTestCase` that the checked code defines, and to each class of the checked code whose mixins, as the facts give them, include `ActionDispatch::Integration::Runner`.

## What the gem ships

The contract writes no signature. It ships as four contracts, with `routed_tests "ActionDispatch::IntegrationTest"`, `routed_tests "ActionDispatch::Integration::Runner"`, `routed_tests "ActionDispatch::SystemTestCase"`, and `routed_tests "ActionController::TestCase"`, each standing on the methods of its own `by:`. The gem gives the route helpers to the tests of a class only where the app holds the reviewed bodies of all of them. Elsewhere it gives none, and `sigfactory untyped` gives the reason, which names the method that the app holds another body of, or that the app cannot load the class, as an app with no Capybara cannot load the system test case.

A test of a controller gets `Sigfactory::RouteTestedHelpers`, the named helpers whose name no other method has (`Writer#tested_routes`, `ControllerTests`):

- No other method of the name can answer in a test or a controller. Then a call gives the path or raises, whichever controller and routes the test holds, so `String` is true of each value. What can answer sits among the ancestors of the test or of its controller, or on that object alone, so a method of the name counts, and keeps the helper away, where the booted app or a text has it
  - on a class above or below a controller or a test, or on what those or `Object` mix in;
  - in a module of the app, or on one object;
  - in a module of a library that a text of the app names (`Facts#route_overrides` gives the modules the booted app holds).
- No text of the app spells the name as a symbol or a string, which may define it or hand it on.
- A def of the name in a class of the app counts too, unless the booted app shows that its superclasses end at `Object` or at Active Record's base class with only classes of the app between, no text gives one of those names to a class otherwise than by `class` (`Above = ActiveSupport::TestCase` opens the test's own class), and the def stands in the class body itself, since whoever runs a block has the method. So `Repo#repo_path` of a model leaves `repo_path` in the test alone.
- No class of the app above the test or among the controllers has a `method_missing`.
- The test's controller is a class of the app that the facts know, by `tests` with one constant or by the test's name, with no `initialize` of the app's. No class inherits from the test. Nothing under `test/` and `spec/` writes `@controller` or `@routes`, draws routes, or changes Rails' own setup. These decide only whether a call that raises is still reported.

## What it stands on

- The marker lines of `stands_on` in the locked actionpack: `integration_session`, `create_session`, and `method_missing` of the integration runner, and `url_helpers` and `method_missing` of the system test case.
- For a test of a controller, `method_missing` of `RoutingAssertions`, `setup_controller_request_and_response`, and the class methods that settle the controller. They are a part of their own (`part: :controller`): the unreleased Rails keeps that `method_missing` on `ActionController::TestCase`, so there a test of a controller gets no helper, and the other kinds of test keep theirs.
- `routed_tests_conformance.rb` runs on the locked archives of Action Pack. It draws a route set of its own, sets the test app to an app with those routes as the Action Dispatch railtie does, and sees the path an integration test, and a plain class that includes the runner, give for a named route they do not define. Where the lock holds Capybara it sees the same of a system test; the shop's lock holds none, so there it does not.

## What it assumes

- The test app is the Rails application, whose routes are a route set, as the Action Dispatch railtie sets it.
- No file of the app defines the methods above again, or `method_missing` in a test. The gem reads this one from the app's texts: a method there with a helper's name, or a `method_missing`, in the test, in what it mixes in, or in a class above it, leaves the helper untyped (`Workspace#ahead_of_routes`). Only a definition that says neither its name nor its owner is taken for granted to be none.
- A class that includes the runner defines no `method_missing` that comes before the runner's.
- `rails/test_help` sets the routes of a controller test to the application's.

## What Lean proves

`RoutedTests.lean` models the bodies the contract stands on: a test passes a name it does not define to the object that includes the app's route helpers (the integration session, or the system test's url_helpers), and a route helper gives the path of its route with the arguments in place.

- `answers_every_route_helper`: for every app, each route helper of its routes answers with the path of its route, when the test class does not define the name itself.
- `no_route_no_answer`: a name the routes do not give gets no answer, so the test raises.
- `a_def_of_its_own_comes_first`: a def of the test class's own answers ahead of the route helper, which is why the contract assumes none.
- `a_controller_test_gives_the_path_or_raises`: where no other method has the helper's name, a test of a controller gives the path of the route or raises, whichever controller and routes it holds.
- `a_controller_test_answers`: with a controller that has the app's helpers, it gives the path.
- `agrees_sound`: the checker that `certify` asks about one run holds the path each kind of test gave to the path the model gives for the conformance's route.

The contract gives no type, only which tests answer the route helpers.
