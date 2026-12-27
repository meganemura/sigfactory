# Read the original expression

Trial 5 produced 22 draft positions by minute 20. At least one was wrong.
A summary kept the method name but omitted safe navigation. The draft
assumed a nil receiver would raise. Reading the expression showed that a
nil receiver would return nil. This comparison uses the same draft.

For example, `items&.empty?` can return nil, while `!!items&.empty?`
always returns a boolean. Check where the receiver comes from and which
branches reach the call. If you cannot establish the contract, leave it open.

Count safe calls reviewed, missed nil paths and unresolved cases separately.
Compare with the next run, then check a second application. A run with no
relevant calls provides no evidence. Revise the rule if misses persist.
