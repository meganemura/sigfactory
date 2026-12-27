# Use analysis time to look for counterexamples

Trial 4 recorded about 997 seconds waiting and trial 5 recorded 1,057.
They used the same model and effort with different first-pass instructions
and test environments. Their total waiting times do not isolate one cause.

In trial 5, 648 of the final analysis's 966 seconds overlapped recorded
waiting. Only 365 seconds were marked as waiting specifically for that
revision. The remaining 283 included concurrent jobs. Count each second once.

One of the 12 remaining claims missed nil because a summary omitted `&.`.
The original expression exposed the mistake. A separate diagnostic persisted
through three revisions. Review the value reaching the reported operation
even when a different change has already fixed a lost type.

For example, `items&.empty?` can return nil. Trace whether nil can reach it,
then follow the result to its consumers. Do not remove nil from a signature
just to silence a diagnostic. Record a possible repair separately. It needs
its own checks. Leave unsupported claims out of confirmed coverage.

Measure the overlap of waiting and analysis again. Count claims reread,
counterexamples found before the deadline, missed nil paths and unresolved
claims. Compare the same application first. Revise the rule if it leaves
waiting and misses unchanged. Check a second application before promotion.
