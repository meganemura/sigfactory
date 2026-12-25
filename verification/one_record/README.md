# One record from find, and a local that `||=` writes

`Model.find(key)` gives an array for a key that is one. Where the def then asks the value for what no array answers, the rule reads the call as one record.

- `random_defs.rb CHECKOUT` makes random defs, asks the rule alone, and lets Ruby run each one with a list as the key: the list must not leave a def that the rule reads. 4,000 defs take 40 seconds.
- `run.rb CHECKOUT FORM...` runs forms in one booted copy of the shop, where a key that no one can type goes in. Its `or_...` forms are of a local that `||=` gives a record.
- `or_writes_cases.rb` is the same for bin/probe in a plain project, where the rule on `||=` does not type its own control: use the forms of `run.rb`.

At c20df8de9 the list gets out where the test of an instance variable counts for a second one (`found = Customer.find(key) if @sure` and later `found.name if @sure`) and other code clears the variable between: another object, a block or a method kept in a local, `self.sure, other = nil, 1`, `self.sure &&= nil`. It is 18 of 3,990 random defs, and no other cause is among them. A key that writes a local (`find(id = key)`) hides that write.
`for one in lists do one << "a" end` leaves `lists` its type, on main too.

- `controller_cases.rb` is a shop file for bin/probe (`ONLY=tap,itself`): the record's own `after_find` reaches the controller through a `CurrentAttributes` and clears the tested variable. At 7b40eeb3c a record is kept where Rails gives a list, for `tap` and `subscribed`; the ways through `view_context`, `request`, `method(:x)`, a kept block, `to_enum`, and `binding` have the same type and were read, not run in Rails.
- `handed_controller_cases.rb` is the same for a commit before the rule. Its control has nil there, so it says nothing.
