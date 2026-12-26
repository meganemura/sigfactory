# The type of a route's key comes back, by who can write the request

`params[:id]` is a `String` again where every route that reaches the read gives `:id` as a required segment of its path.
The type was [withdrawn on 2026-12-22](22-route-keys-withdrawn.md), because the rule asked whether each file of the app looks harmless, and files that no list named could run.

## The question now

A write has to name what it writes.
So the rule asks every text of the app, its tests and templates too, for the names that reach the parameters of a request: `params`, `parameters`, `path_parameters`, their writers, the variable `@_params`, Rack's `update_param`, and the header `action_dispatch.request.path_parameters`, written as a call, a definition, a symbol, a string, or code in a string.
Each place counts as a write unless it is on a list of reads.
A constraint, a subscriber, a resolver, and a folder that the running app adds need no rule of their own: each of the seven forms of the withdrawal spells one of the names.

The query and the body do not count, since a key of the path wins over both.

It takes for granted what the types of other values of a library do: no code replaces a library's value under a hidden name.

## Ways in that name no parameters

The first draft asked only for the names above, and an attack found 20 forms that go around them.
They fall into five groups, and each group is now a question of its own.

- **Code in a string.** `eval("given = params; given[:id] = 1")` holds the word without a call beside it. Any string that holds the word and a sign of code counts.
- **Another request, or another env.** `controller.request = other` and `request.env.replace(other)` name no parameters. A writer of the request counts, and so does an env that is used in any way but by one key that the text spells.
- **No route at all.** `GoodsController.action(:show)`, routes drawn after the boot, and `GoodsController.new` run an action or a reader with no path. Each of them counts. A view can be rendered with no request too, as `GoodsController.render(:show)` and a broadcast do, and that is plain code. So a method that a view may run holds no key: what `helper_method` names, what a view calls on its controller, the layout, and the methods that a library calls by name.
- **The reader itself.** A text that opens, refines, or hands on `ActionController::Parameters` or `ActiveSupport::HashWithIndifferentAccess` counts. Asking for the class, or making an object of it, does not.
- **A controller test.** `ActionController::TestCase` hands its action the path's keys with no router, and a list stays a list there. The draft listed what gives a list, and `"1 2".scan(/\d/)`, `1 == 1`, and the parameter of a helper were not on the list. Now the test has to show that the value ends as one `String`: a literal, an id, a column that holds a `String`, `to_s`, or a name whose every value is one of these.

Two more stay on the side of the booted app.
`constraints(->(given, request) { given[:id] = 1 })` gets the Hash of the path itself, and Rails looks at how many arguments the constraint takes, so no key is given where one takes two.
A template that the app reads from a file of data can hold any code, so a text that names Action View's templates or resolvers, or that runs a string which is not written there, counts as well.

The older rule on the files of the controllers held every read of an application back for one line, `Current.request = request` in a concern.
The question to all texts takes its place, since it finds every write that the older rule found and says which key it is for.

## Names that stand for more than one thing

A second attack ran 17 more forms in a booted app, and nine of them gave `params[:id]` another value.
None needed a new group; each took one of the names above for less than it can be.

- **The name of an action handed on.** `GoodsController.public_send(:action, :show)` and `GoodsController.method(:action)` run an action too. The words `action`, `dispatch`, `process`, and `process_action` count now unless the call that takes them is known to read a column, a key, or a title.
- **The variable of the env**, `:@env`, counts as `:@_params` does.
- **An action taken for a path.** `get "#{:show}"` and `get show_path` with `def show_path = :show` ask for an action. A text is a path only by its first part, and a `_path` helper only where no text defines the name.
- **A name that another object answers.** `picked` was read from the def of another test, while this test had a reader or a module of the application with that name. A def counts only in the class body or the block around the call.
- **`id` of something that is no record.** `Struct.new(:id)` gives back the list it was made with, and so does a model whose primary key is a list. A place that may make a reader of the name takes the answer away.
- **`true.to_param`** is `true`, so `to_param` is asked of its receiver.

Routes that a text hands on under another name, and a spec that gives the controller one, count as well.
Asked about the texts of the four applications that the project measures, with no boot, the rule holds back the same keys as before.

## A trap in the probes

The probes of the withdrawn type asked for the type of the action.
An action's result is `void` since then, and every probe said "ok" whatever the rule did.
Each now asks a method whose value the action keeps, and a control that must stay a `String` stands beside them.
