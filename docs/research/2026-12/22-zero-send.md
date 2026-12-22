# A computed send with no remaining arguments

Base d9bd12a6 plus the literal relay hold from 696a81d9.
The saved text-only Writebook results held 65 parameter decisions at
one computed send. These are first refusal reasons. Eliminating the
first reason need not establish a type.

Compare SIGFACTORY_SEND_ARITY=0 and zero with SIGFACTORY_CHECKER=scarp
and body inference, using sigfactory rbs and sigfactory check --frozen
--json --no-baseline in separate copies of the same gem. The zero mode
does not enable the broader count experiment. It checks explicit
receiver send calls with exactly one local selector, no block, and
agreement between checker and Prism. Every send on that source line
must qualify. Reject a possible definition of send or parse failure.
Keep ordinary holds for computed self sends, method acquisition,
literal relays, splats, keyword packets and optional-only targets.

Under ordinary Ruby argument binding a required parameter cannot bind
from an empty positional and keyword packet. SelectorRelay.zero
(49833bb2) concerns only pinned dispatch without argument synthesis.
An overridden send can inject an argument. Method objects can take
arguments later. Runtime replacements, arbitrary missing-method
handlers and unobserved wrappers remain outside the evidence. This
is a disabled experiment, not a proof of dispatch completeness.

Run bundle exec ruby -Itest test/parameters_test.rb. The suite passed
38 tests with 411 assertions. The two eligible source lines in the
Writebook copy each contain two explicit sends.

Both copies took three rounds. The generated RBS gained four parameters
from zero, three Symbol parameters and one existing URI library union
with ten arms. The latter should be reviewed separately for utility.
Methods stayed at 51 and variables at zero. Of the 65 initial holds,
48 next encountered an untyped input, ten unresolved calls, two
argument mismatches and one other send. No lost type was observed.

The frozen diagnostic counts were 1,227 and 1,230. One unrelated
diagnostic changed its type variable number. The three new missing
method diagnostics involve inquiry, present? and downcase. The first
two require checking the Rails contracts in a booted comparison.
Repeated nullable reader calls need separate stability evidence even
when a presence test succeeds. Do not suppress the diagnostics or
assume a repeated read returns the same value. These are local
text-only decisions and diagnostics, not application KPIs.

## Downstream sensitivity

Match the 48 first refusal rows to frozen checker calls by path, line
and selector. Of these 27 showed untyped locals, ten sends, two
instance variables, four keyword packets and two ambiguous sites.
Three did not show an untyped raw positional. Resolving one sibling
of a parallel URI conversion alone would leave both sinks dependent
on the other, still uncertain input.

Six rows depend on the two public edit keywords of Leaf::Editable.
For an upper bound only, intercept the generated file maps returned by
Signatures::Writer#files and #files_for in a scratch process on 207c3372.
Replace the two untyped optional keyword types on edit with
`(::Hash[untyped, untyped] | ::ActionController::Parameters)` for
leafable_params and `::Hash[untyped, untyped]` for leaf_params.
Include an empty ActionController::Parameters declaration in this
plain gem copy. Use separate directories for both modes. No production
source or checked Ruby was rewritten.

| Empty-tail exclusion | Hypothetical inputs | Typed private parameters | Rounds |
| --- | --- | ---: | ---: |
| off | absent | 0 | 3 |
| zero | absent | 4 | 3 |
| off | supplied | 0 | 3 |
| zero | supplied | 10 | 4 |

All arms had 51 method and zero variable decisions with types.
The six additional parameter types include the second hop through
record_new_edit? to will_change_leafable?. The hypothetical inputs
are not inferred. A public entry may have unseen callers. Its empty
hash defaults, the different controller implementations, parameter
filtering and actual key and value types require separate evidence.
Do not count this weak container experiment as a user-facing gain.

An ordinary frozen check rejected the injected signatures as stale.
Repeating the check with the same scratch interception as generation
gave 1,228 diagnostics with supplied inputs alone and 1,232 together,
both exit 1. The empty namespace changed two missing constant reports.
Both arms added an empty collection warning. The combined arm also
reported missing select on the synthetic union. An empty declaration
cannot validate the Rails behavior.
