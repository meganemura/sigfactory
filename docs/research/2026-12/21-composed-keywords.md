# Two independent bindings at a conditional return

Combine 513e8079 with 65ea39df on f0e3571a. With types_from_bodies
enabled, toggle SIGFACTORY_LITERAL_SIBLINGS and SIGFACTORY_SCALAR_DEFAULTS
independently in the same workspace. Run bundle exec ruby -Itest
-rcomposed_keywords_test test/parameters_test.rb under each checker.

A private method selects between a supplied literal label and an
omitted literal fallback. The condition is the result of an ambiguous
conversion. It must remain untyped, as a failed conversion can return
nil. The return type follows when both alternatives are strings,
independent of the condition. Test both outcomes at runtime.

| Siblings | Defaults | Typed label and fallback | Typed conditional result |
| --- | --- | ---: | ---: |
| off | off | 0 | 0 |
| on | off | 1 | 0 |
| off | on | 1 | 0 |
| on | on | 2 | 1 |

Repeat the first arm to detect stale results. This synthetic interaction
does not imply an interaction on the target. In the CodeTriage extraction
from 21-scalar-defaults.md, replace the count input with a local assigned
Integer("1", exception: flag) before the original call. The Scarp matrix
gives 0/1/3/4 typed make_shield parameters and 0/0/1/1 typed returns for
that method. The wrapper stays untyped. These gains are additive.
The modified caller is artificial and supplies no application KPI.

Retain the caller completeness, stable lookup and inert default
assumptions of the individual experiments. Any subsequent default
expression assigning to the label would invalidate the result. Neither
switch is suitable for promotion without independent checks.
