---
name: sigfactory-rails-contracts
description: Check or repair a shipped Rails or gem contract against the locked library.
---

## Outcome

Resolve a contract queue item by aligning the shipped signature, implementation evidence, Lean model and executable conformance. Submit the correction and recheck after integration.

## Evidence

Run the folder tests, `bundle exec ruby verification/contracts/contracts_test.rb` and `bundle exec bin/test`. Require passing cases for every modeled branch, rejection outside the domain and an explained signature diff.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). No coverage-driven additions. Read the locked implementation and verify actual dispatch. Withdraw unsupported claims. Include run links and slot costs and follow default output changes through changelog and runtime review. Never bless an unread body.

## Start

Read `verification/contracts/README.md`, `docs/goals.md` and the contract README. Use `ruby bin/queue contract next --claim --as NAME` for queue work. See [field notes](references/cases.md) for examples.

## Traps

- Check conflict blocks, yielded arguments and permission state as well as fresh keys.
- Before review, boot the shop and run `sigfactory rbs` with both Steep and scarp. Show that the control gets the promised type. Then override the method separately on the receiver's class, its parent and a module mixed in through global configuration. Check that the shipped type disappears wherever the override wins.
- For a nested def installed by `module_exec`, review its lexical key and check dispatch on the installation host. Test a prepended replacement there.
