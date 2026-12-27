# Record a decision for each gap

Use the private inventory as the index. Beside each position record one
source path and line you inspected, the expression or operation that matters,
a concrete candidate type or an interface with its required operations,
and your reason to draft it or keep it out. One shared fact can support
several positions if you explain how it reaches each one.

For example, a fictional shop has a method that accepts a product.

| Position | Private source evidence | Candidate | Decision |
| --- | --- | --- | --- |
| Product argument | shop.rb:8 passes products.first, which can be nil | Product | Reject because the collection can be empty. Trace the nil path before trying Product? |
| Cart total | shop.rb:17 returns cents on success, nil on cancellation | Integer? | Draft after checking the producer of cents and both paths |

Save rejected ideas outside the signature tree. A generic reason, the
checker message alone, an arbitrary guess or a filler type leaves a gap
untouched. If evidence is missing, move on and return to it later. Do
not invent a candidate to finish the pass. Report incomplete verification
at the deadline.

Count distinct initial gaps with a supported proposal and with a rejected
candidate separately. A rejected idea never earns coverage. Separate
unverified promises from confirmed types and count counterexamples even
when the author later withdraws the draft. Share only aggregates.

Trial 5 recorded 193 skips with 189 different explanations but the number
of original expressions inspected could not be recovered. Compare how
many decisions can be traced to source, how many drafts were wrong and
how many positions were confirmed before retaining this candidate rule.
