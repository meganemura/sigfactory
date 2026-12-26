# What a gem gives the spec groups

`sigfactory check` with `Sigfactory.check_tests = true` reported 935 places on Lobsters, and most of those in `spec/` were false.
`visit` and `fill_in` in a feature spec, the matcher `parse` that Parslet defines, and `RSpec.feature` do exist at run time, but the signatures did not say so.
This note records why, and what the facts hold now.

## Where the names come from

`rspec-rails`, Capybara, and FactoryBot put their modules into spec groups through RSpec's configuration, as `config.include Capybara::DSL, type: :feature` does.
sigfactory read the `config.include` lines of the app's own files, and knew what rspec-rails registers from a contract. A line inside a gem was read by nobody.

Two more kinds of name come from a `require` in a spec file:

- a method that a library adds to another one, as Capybara adds `RSpec.feature`, and
- a matcher that a gem's file defines, as `require "parslet/rig/rspec"` does, often in the one spec that needs it.

## What changed

The facts already require the libraries of the test helpers, in a process of their own that ends right after.
In that process they now also read:

- **The registered modules.** RSpec keeps each `include` with its filter. A module counts for every group where it has no filter, and for the groups of a type where the filter is `type:` alone. One with another filter is left out, since the text of a group does not always say whether it matches.
- **The libraries that a require changed.** After the last require, a class or module that another library's file changed is described again as it stands then.
- **The requires of the other files** under `spec/` and `test/`, and not only of the helpers.

RSpec keeps the registered modules in instance variables that are not a public API. Where they do not have the shape that sigfactory knows, it reads none.

## Measured

Lobsters, on one checkout before and after, with types from bodies, templates, and tests on:

| | before | after |
|---|---|---|
| places that `check` reports | 935 | 450 |
| free names that tydy can rename | 395 of 641 | 395 of 641 |

487 places went and 2 came back under another line; those two were there before.
The names do not move: a call of `visit` stood in the way of no name of the app.

One expectation of a test was wrong. It said that a mailbox group has no `assert`, but rspec-rails includes its fixture support in every group where Active Record is loaded, and `assert` comes with it.
A real group of type `:mailbox`, and one with no type, both answer it.

## What it does not see

A module that a file of the gem registers only when a spec runs, one with a filter other than `type:`, and one that `config.extend` or `config.prepend` registers.
Six places on Lobsters name `user_path` in a feature group, which gets the route helpers from the body of a concern's `included` block.
