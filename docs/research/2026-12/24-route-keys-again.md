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

## Two ways in that spell no name

- `constraints(->(given, request) { given[:id] = 1 })` gets the Hash of the path itself. Rails looks at how many arguments the constraint takes, so the boot side does too, and gives no key where one takes two.
- A test of `ActionController::TestCase` hands its action the path's keys with no router. `params: { id: [1] }` stays a list there, and a `to_param` of the app can give a number. The keys given such a value stay untyped.

## A trap in the probes

The probes of the withdrawn type asked for the type of the action.
An action's result is `void` since then, and every probe said "ok" whatever the rule did.
Each now asks a method whose value the action keeps, and a control that must stay a `String` stands beside them.
