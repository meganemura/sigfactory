# Which class stands behind a helper's view

A helper's text calls another helper's method on self, and the signatures write self as `H::_View`, an interface. A rename tool cannot say which method such a call reaches, so it refuses. A rule on paper lists the classes behind the interface, `%a{implemented_by: ...}`, where the signatures place them all and nothing else holds the module.

`replay.rb` renames `BadgeHelper#badge`, which `CardHelper#card` calls, in a copy of the fixture shop, and runs the app or its test before and after. `cases.rb` holds 33 ways for an object to run `card`. `rule.rb` stands in for the rule, since no code follows it yet.

| The list stands where | written, same result | written, another result | refused |
| --- | --- | --- | --- |
| the rule on paper holds (`RULE=paper`) | 3 | 17 | 13 |
| each called name has one def (`RULE=one_def`) | 4 | 0 | 29 |

One of the 17, `gem_controller`, is what the rule's fourth condition is for, which `rule.rb` does not ask.

## What the list misses

- **What the class answers through.** A controller's method that `helper_method` shows is a method of its own on the view. The call in the helper is left as it was, while the method is renamed: `controller_helper_method`, the most ordinary of the 17. The view's copy needs `%a{forwards_to: ::ApplicationController#shade}`.
- **A test of a helper.** In `ActionView::TestCase` self is the test, which defines a stand-in for the other helper's method, or takes it from a class above it or a module: `test_stub`, `test_stub_above`, `test_stub_module`. No signature shows the test including the helper.
- **A view with a method of its own**, or with another module, and not H: `view_context` that extends its view, `def view.badge`, `helper(PlainBadge)` in a method, `helper_method` in a test.
- **The method without the module**: `CardHelper.instance_method(:card).bind_call(self)`, `define_method(:shown, ...)`, `module_function`.

## The condition offered

Ask for the name and not for the objects. A list, or the member's own mark, stands where each name that the helper's text calls has **one definition** in the app's files, its tests, and its templates, and where every view and every test class of the booted app that answers the name answers it with that definition, itself or through `helper_method`. Then it does not matter which object runs the helper: it runs that definition, or it has no such method before the rename and after it.

- Of the 17, `Redefined.definitions` names a second definition in 15 and the booted app names it in `gem_controller`. `controller_helper_method` has one definition, and with the forwarding mark its rename is written and right.
- In Campfire, helpers call 6 names of other helpers, and in Lobsters 4. Each has one definition. One of Campfire's is a controller's, so it needs the forwarding mark.
- The interface should hold only the names the helper's text calls, as a record's interface does. Today it holds all that the views answer, so a rename of any helper method leaves an interface that a class no longer fits, the type checker refuses the signatures, and the rename is put back after it was written, though the plan names no reason against it.

```bash
ruby verification/view_implementers/replay.rb <scratch folder> <tydy checkout>
RULE=one_def ruby verification/view_implementers/replay.rb <scratch folder> <tydy checkout> plain test_stub
```
