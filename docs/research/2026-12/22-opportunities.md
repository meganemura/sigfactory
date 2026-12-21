# Which next rule types the most, and what does it need?

The engine names one reason for each untyped slot. A rule that removes that reason often types less than expected, because the slot had another reason behind the first.
Here we list **every** need of each slot, ask which needs close together, and then hold the answer against real rounds.

The scripts are in [verification/opportunity](../../../verification/opportunity/README.md).
The numbers are in [22-opportunities.json](22-opportunities.json).
None of them is a published result, and most are ceilings: they show what a rule would be worth, not that it is sound.

## Setup

- Code: `4469f1a4`, a research line that joins the lookup, yield, leaf result, and tag rules behind switches. Writebook's `send` arity run uses the same code.
- Apps: Campfire `8a58768a`, Writebook `45422f2d`, Lobsters `264d5897`, CodeTriage `b1041cb`. Checker: scarp.
- Unit: a slot the rounds decide (a method result, an instance variable, a private parameter). Slots: 1,453, 813, 1,380, and 595. This is not the denominator of the published yardstick.
- "Joint" means ten switches on: `LOOKUP_PREMISE`, `YIELD_INPUT`, `LOOKUP_CONTRACTS`, `VIEW_TAGS`, `LEAF_RESULTS`, `TAG_EXITS`, `BOOT_FOOTPRINT`, `JOIN_TAIL`, `COMPACT_JOIN`, and `JOIN_SELECTOR`. "Base" for the ceilings adds `GENERIC_TAIL`.

## Do engine rules and contracts add up?

**Hypothesis.** A contract gives nothing where the engine cannot carry its type, and the other way round.

**Experiment.** Four Campfire runs with the same app, code, and settings: no switch (A), the eight engine switches (B), the two contract switches (C), and all ten (D).

**Result.** A 45, B 210, C 45, D 271 typed. The interaction D − B − C + A is **+61**, all method results. No slot was lost and none changed its type.

**Decision.** A contract that measures zero alone is not worthless. Compare it with the engine rule it feeds. By design one contract switch needs `LOOKUP_PREMISE` and `TAG_EXITS` needs one of the contracts, so part of the +61 was built in.

## Do the gains carry over to other apps?

**Result.** No.

| App | No switch | Joint | Joint + `GENERIC_TAIL` |
| --- | ---: | ---: | ---: |
| Campfire | 45 | 271 | 285 |
| Writebook | 181 | 184 | 192 |
| Lobsters | 418 | – | 422 |
| CodeTriage | 135 | – | 136 |

No slot was lost in any of them.


**Decision and next test.** Rank a rule over all apps. A rule chosen on Campfire alone may be a rule for Campfire.

## Which gaps are common?

Lower bound of what each gap frees alone, from the graphs:

| Gap | Campfire | Writebook | Lobsters | CodeTriage |
| --- | ---: | ---: | ---: | ---: |
| the controller's `render` | 11 | 24 | 13 | 5 |
| a changed collection withholds its whole def | 0 | 0 | 36 | 14 |
| a folder that the check does not read | 13 | 0 | 82 | 8 |
| `Parameters#[]` | 12 | 3 | 1 | 4 |
| `perform_later` | 10 | 1 | 4 | 3 |

The untyped slots by who can free them:

| | Engine | Contracts | Both | A new proof | Cycle | Refused by the text |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Campfire | 295 | 280 | 40 | 358 | 21 | 44 |
| Writebook | 169 | 152 | 14 | 184 | 2 | 22 |
| Lobsters | 362 | 143 | 53 | 120 | 76 | 28 |
| CodeTriage | 129 | 82 | 62 | 123 | 12 | 13 |

"A new proof" is mostly parameters of public methods and calls by a computed name. The split follows the patterns in `rank.rb` and is a judgement, not a measurement.

The same contract can fail for another reason in each app. The shipped `render` contract does not stand in Campfire since its ERB engine is Herb, and in CodeTriage most templates are Slim. In Lobsters it stands, but it has no `json:` form, which 33 of 57 untyped calls use. So look at the reason per app before writing a contract.

## Can one line keep a whole app untyped?

**Result.** Yes, and it is the most common shape we found. In each case the rule is right to be careful, and too wide:

- Four unresolved calls of `new` keep all 54 constructor parameters of Campfire untyped.
- Two `send`s of a computed name keep all 74 private parameters of Writebook untyped. Reading the number of arguments frees 11.
- Three calls by a computed name keep the shipped `render` contract out of Writebook, though every template there passes its gate. One of them is in a test and has a constant receiver.
- One write in a response block withholds `@title` in 23 classes of Lobsters. The existing switch `RESPONSE_BLOCKS` frees 29 slots.

**Decision and next test.** For such a site, ask what this receiver, this number of arguments, and this name can reach. That is worth more than another rule for one shape of value.

## What does each candidate give in real rounds?

Each row is one change over the base. "Ceiling" means that a condition was removed or a type was put in by hand.

| Change | Kind | Predicted | Measured | Lost |
| --- | --- | ---: | ---: | ---: |
| `GENERIC_TAIL`, Campfire | switch | 13–16 | +14 | 0 |
| `GENERIC_TAIL`, Writebook | switch | – | +8 | 0 |
| `SEND_ARITY`, Writebook | switch | 11–17 | +11 | 0 |
| `RESPONSE_BLOCKS`, Lobsters | switch | 27 | +29 | 0 |
| an unresolved `new` reaches no constructor, Campfire | ceiling | 5 | +5 | 0 |
| the same with `self` as an argument | ceiling | 19–21 | +15 | 0 |
| the same with literal defaults | ceiling | 28–30 | +24 | 0 |
| literal constants typed, Campfire | ceiling | 12–37 | +8 | 0 |
| 17 library declarations, Campfire | ceiling | – | +48 | 1 |
| `render` and `RESPOND_TO`, Writebook | ceiling | 43 | +35 | 0 |
| `render` and `RESPOND_TO`, Lobsters | ceiling | 41 | +21 | 0 |
| `render` and `RESPOND_TO`, Campfire | ceiling | 16 | +12 | 0 |
| `render` and `RESPOND_TO`, CodeTriage | ceiling | 8 | +8 | 0 |
| a collection withholds lines, not defs, Lobsters | ceiling | 36 | +16 | 0 |
| the same, CodeTriage | ceiling | 14 | +5 | 0 |
| `extras/` checked, Lobsters | setting | 82 | +17 | 0 |

The three rows on `new` are over the joint run without `GENERIC_TAIL`. The rows on collections have `RESULT_FLOW` on both sides.

**How good is the prediction?** Where one gap closes, it is close. Where a value then goes through more code, it is up to twice too high or more: the next refusal shows only after the first is gone. For the unread folder it is useless, since the graph knows nothing of a def that the checker never read.
A prediction from the graph alone also missed that `respond_to` gives nothing without `render`, and that each controller of Lobsters has a `render` of its own. Both were found by the run, and the graph now follows the arms of `respond_to`.

All of them together on Lobsters (`RESPONSE_BLOCKS`, `RESULT_FLOW`, `RESPOND_TO`, the lines, the nil rule, `render`, and `extras/`): 422 → **515** of 1,384. The parts alone add up to 88, and together they give 93. So Lobsters does move, but by other rules than Campfire.

## Which pair gives more together than alone?

**Hypothesis.** A call on a value that may be nil stops the flow. `Current.user` is `User | nil`, so a type for it alone stops at the next call. The checker reports `Current.user.rooms` and types it untyped.

**Experiment.** On Campfire, over the base of 285: calls on nil that raise give no value (B), readers of `Current` typed by hand (C), and both (D).

**Result.** B +2, C +3, D **+25**. The interaction is +20, and no slot was lost.

**Counterexample.** An app or a gem that gives `NilClass` the method, or a `method_missing`. Then the call returns, and the type is wrong.
On CodeTriage the same experiment gained 9 and lost 2. We have not explained the two losses.

**Decision and next test.** Build the nil rule before more contracts that give a nullable type. Test it with `NilClass` reopened, with `&.`, and with a rescue around the call.

## Which call makes a typed action lose its type?

**Hypothesis.** The checker marks a result when an untyped argument may have chosen the overload. We drop such a type for the whole method. We expected most marks to come from calls outside the value.

**Experiment.** In the runs with `render` typed by hand, take each method that the checker types in full and only the mark withholds. Ask if the untyped argument is in the value of an exit, or only elsewhere in the method.

**Result.** Most marks are right about the place: the argument is in the value.

| | Lobsters | Campfire | CodeTriage | Writebook |
| --- | ---: | ---: | ---: | ---: |
| Marked, otherwise typed | 37 | 18 | 10 | 6 |
| Untyped argument only outside the value | 5 | 0 | 1 | 0 |

The most common call is `redirect_to` with a target of unknown type. The shipped contract gives an Integer for a String, a Proc, or an Array, and untyped for any other target. But the last statement of `redirect_to` sets the status, so its value does not depend on the target.
One declaration that always gives an Integer, put in by hand (a ceiling, no slot lost):

| | Lobsters | Campfire | CodeTriage | Writebook |
| --- | ---: | ---: | ---: | ---: |
| Base | 422 | 285 | 136 | 192 |
| `redirect_to` | 442 | 295 | 139 | 193 |
| `render` + `RESPOND_TO` | 443 | 297 | 144 | 227 |
| Both | 466 | 308 | 149 | 229 |

**Counterexample.** A target that is a Hash with a `status:` whose `to_i` gives no Integer. An app that defines its own `redirect_to`; none of the four does.
Also, a second overload that takes anything and gives untyped brings the loss back: CodeTriage then gains 0.

**Decision and next test.** Ask for a proof of the status result, then write the contract with one overload. We looked for other contracts with the same shape: only `redirect_back_or_to` (4 calls in Lobsters) and the tag builder with a block have it on a value.

## What do we propose?

In this order:

1. `redirect_to` with one overload that gives an Integer, once its premise is proved.
2. Switches that exist, one at a time with their own review: `GENERIC_TAIL` (after its fresh name is proved to change nothing), `RESPONSE_BLOCKS`, `RESULT_FLOW`.
3. `render json:`, `plain:`, and `html:` in the shipped contract, and a gate that looks at the receiver of a computed call. Then `RESPOND_TO`.
4. A collection withholds only the lines that read it.
5. The nil rule, then the readers of `Current`.
6. The private class object, for constructor parameters.

## What is still open?

- No soundness claim is made for any ceiling here.
- Constructor and private class experiments used one app.
- The graph has no "or", so it cannot say that two contracts are two ways to the same type.
- Whether `sigfactory init` should check every folder the app autoloads is a choice about the denominator, too.
