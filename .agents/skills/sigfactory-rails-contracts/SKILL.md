---
name: sigfactory-rails-contracts
description: Check or repair a shipped Rails or gem contract against the locked library.
---

## Outcome

Align the shipped signature, locked source, Lean model and conformance. Submit the correction and recheck after integration.

## Evidence

Run the folder tests, `bundle exec ruby verification/contracts/contracts_test.rb` and `bundle exec bin/test`. Require passing cases for every modeled branch, rejection outside the domain and an explained signature diff.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). No coverage-driven additions. Read the locked implementation and verify actual dispatch. Withdraw unsupported claims. Include run links and slot costs and follow default output changes through changelog and runtime review. Never bless an unread body.

## Start

Read `verification/contracts/README.md`, `docs/goals.md` and the contract README. Use `ruby bin/queue contract next --claim --as NAME` for queue work. See [field notes](references/cases.md) for examples.

## Traps
- For template: keep verified literal paths and test an object with its own render, including a String subclass. Check what Rails normalizes before dispatch. A positional path still becomes `template:`, so a custom renderer for that key must still close the gate.
- Test fresh keys and conflicts, including yielded arguments and permissions.
- Before review, boot Shop. On Steep and scarp, `sigfactory rbs` must type the control and withdraw the type for winning overrides on the class, parent or globally mixed-in module.
- For `require`, vary the entry file and search order together. Shadow the helper or dependency on an existing path, prepend a path before or inside the helper, and try a later `require_relative` that removes the method. Check loaded files and final dispatch.
- For nested defs installed by `module_exec` check the lexical key, host dispatch and a prepended override.
- When fitting a contract to a single-argument implementation, an absent `&block` can mislead you into rejecting valid callers.
  Try zero, one and two arguments with and without a block. Count yields separately from rejected calls.
  Rails 8.1 `ActionController::Parameters#merge` accepts a block with one hash and ignores it, even on a conflicting key.
- When a gem receives an object through a handwritten interface, checking calls in the application alone can miss required methods.
  Trace the installed gem's delegates and try an object implementing only the proposed interface.
  Bundler 4.0.12's lockfile parser can call `split` even if a draft lists only `match?`, `strip` and `each_line`.
- Check class and instance proxies separately. A controller class can answer helper calls through an empty view while lacking the route mixins of a request view.
