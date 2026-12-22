# 22: Which calls does a typed receiver refuse for no reason?

## Question

A value that gets a type gets its calls checked too. Does the check then refuse calls that Rails takes?

**Experiment.** `sigfactory check` ran on Lobsters before and after the relation contracts of this day, and each new line was read against the app's code.

**Result.** Of the new lines, two were false. `eager_load(:story, { comment: :story }, :tag)` was refused, since the signature took a hash only as the last argument. `user.email_mentions?` was refused, since the facts left out every method in the module of generated attribute methods. A gem had Active Record define that one for a key of a store, which is no attribute. Both calls were unchecked before, because their receiver was `untyped`.

**Decision and next test.** The signatures take a hash or an Array beside the names, and still refuse a misspelled name. The facts keep a generated method whose name belongs to no attribute. Count false lines beside typed slots in each later change of a contract.

After the fix, two new lines remain on Lobsters. Both read a method of a value that can be nil (`pick`, `first`), so they are true.
