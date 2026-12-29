# Conditional coverage

The cells show complete value forms / determined normal types. Every
determined type needs premises, including identity and exit coverage.
Unconditional types, inferred interfaces and void count zero in every cell.
See README.md for the fixed inputs and the distinction between reading a
whole body and knowing its tail.

## Four pinned applications

| Front end | Library | Results (1,640) | Fields (505) | Parameters (639) |
|---|---|---:|---:|---:|
| Current | Off | 915 / 106 | 375 / 62 | 300 / 15 |
| Current | On | 915 / 145 | 375 / 71 | 300 / 19 |
| Graph | Off | 1,207 / 145 | 389 / 65 | 305 / 16 |
| Graph | On | 1,207 / 211 | 389 / 76 | 305 / 21 |

With signatures held fixed the graph gained 66 results and lost none
(4.02 percentage points). Without signatures it gained 39 and lost none.
Signatures alone gained 39 in the current front end and 66 in the graph.
The interaction is 27. The graph retained 292 additional whole forms.
Of those 292, 22 were determined without signatures and 35 with them.
In the last cell 19 determined results had an opaque prefix or subexpression.

Across all three families the last cell left 2,476 unresolved. The leading
single causes among 1,544 were external calls (537), no visible caller
(361), opaque block (178), syntax (130) and local read (122). The leading
combinations among 932 were external call and receiver (459), local and
receiver (67), no visible caller and receiver (50), missing input and
receiver (43), and receiver and syntax (42). Each combination counts once.

## Two shops and six gem libraries

The existing whole-body diagnostic gave 2,607 results, 718 retained and
1,889 blocked at these heads. The historical count used different inputs.

| Front end | Library | Results (2,607) | Fields (1,292) | Parameters (4,187) |
|---|---|---:|---:|---:|
| Current | Off | 718 / 141 | 1,101 / 72 | 2,398 / 107 |
| Current | On | 718 / 156 | 1,101 / 89 | 2,398 / 120 |
| Graph | Off | 1,008 / 305 | 1,123 / 177 | 2,420 / 144 |
| Graph | On | 1,008 / 345 | 1,123 / 196 | 2,420 / 168 |

This cohort did not contribute to the gate. Across the three families,
5,258 had one cause, led by no caller (2,260), local (975) and syntax
(607). Of 2,119 with overlapping causes, the leading combinations were
local and receiver (488), no caller and receiver (274), external call and
receiver (199).

## Separate Rails sensitivity test

Run the following after the four cells. Only this experiment assumes an
unknown send follows a specific protocol based on its name. Start each
trial from the same graph with signatures and replace the unknown normal
result of one message family. Preserve safe navigation. No trials stack.
The ranking is by additional slots, including downstream propagation.
Review dispatch, versions, arguments, overrides, nil and ordinary returns
before trusting any of these assumptions. The numbers cannot establish
that Rails receives the calls.

~~~sh
ruby -W0 -Ilib "$d/rails.rb" "$PRIVATE"/{writebook,campfire,codetriage,lobsters}
~~~

| Candidate | Tag | Sites | Results | Fields | Parameters | Total |
|---|---|---:|---:|---:|---:|---:|
| head | bool | 52 | 26 | 1 | 1 | 28 |
| present? | bool | 38 | 14 | 2 | 0 | 16 |
| html_safe | ActiveSupport::SafeBuffer | 6 | 3 | 0 | 0 | 3 |
| blank? | bool | 3 | 2 | 0 | 0 | 2 |
| hours | ActiveSupport::Duration | 1 | 0 | 1 | 1 | 2 |
| params | ActionController::Parameters | 82 | 2 | 0 | 0 | 2 |
| valid? | bool | 2 | 2 | 0 | 0 | 2 |
| in? | bool | 3 | 1 | 0 | 0 | 1 |
| persisted? | bool | 1 | 1 | 0 | 0 | 1 |
| request | ActionDispatch::Request | 15 | 1 | 0 | 0 | 1 |
| touch | bool | 3 | 1 | 0 | 0 | 1 |
| truncate | String | 2 | 1 | 0 | 0 | 1 |

The other 42 candidates yielded no additional slots, including candidates
with no matching site. No trial is part of the 160-result threshold.

## Runtime evidence

The four model or unit runs exercised 155, 303, 128 and 436 cases in
the command's application order. Three suites passed. The second reported
11 failures in link previews and 14 errors (seven resolution failures and
seven video or preview errors). The run was offline throughout. Counts
include observed events from incomplete tests. They are lower bounds on
the coverage needed to verify any candidate.

| Cell | Results observed / refuted | Fields observed / refuted | Parameters observed / refuted |
|---|---:|---:|---:|
| Current, off | 20 / 0 | 7 / 0 | 4 / 0 |
| Current, on | 29 / 0 | 13 / 1 | 7 / 0 |
| Graph, off | 36 / 0 | 8 / 0 | 4 / 0 |
| Graph, on | 58 / 0 | 16 / 1 | 8 / 0 |

One field is refuted in both signature arms. Numeric addition with a Rails
duration returned a duration outside the core numeric overloads. Selecting
declarations by receiver and message does not establish argument coverage.
This field was untyped in the product. It stays in the frozen prediction
totals as a failed candidate. Removing the directly refuted field leaves
70 and 75 unrefuted field candidates respectively. Unobserved candidates
and downstream consequences remain unverified.

Two more mismatches involved a nested constructor and relative library
return names. Qualifying them covered the recorded classes. A fourth was
a comparison artifact because Ruby's Mutex and Thread::Mutex are identical.
The spelling fixes changed neither aggregate matrix nor the sensitivity
ranking. The graph increased result predictions by 66, below 160. Stop
before proof work. No production change follows from these data.

## Product comparison

Among the predicted slots, the following were untyped in the product.
The three counts are results, fields and parameters, respectively.
These are intersections, not additional verified product types.

| Cell | Untyped | Absent | Interface | Void |
|---|---|---|---|---|
| Current, off | 0 / 2 / 4 | 1 / 5 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| Current, on | 1 / 3 / 4 | 1 / 5 / 0 | 0 / 0 / 1 | 0 / 0 / 0 |
| Graph, off | 0 / 3 / 4 | 5 / 5 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| Graph, on | 2 / 4 / 4 | 5 / 5 / 0 | 0 / 0 / 2 | 1 / 0 / 0 |

The last completed product inventory was read after init wrote its
signatures with both inference and template checks enabled. Its subsequent
baseline diagnostics are outside this comparison. The other three used
the inventory after the rbs command. Of the ten untyped intersections in
the graph with signatures, one is the refuted field above.
