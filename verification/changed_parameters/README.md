# A list put into the parameters of a request

The rule: a value typed as the parameters of a request is no collection that a change makes wrong, so a write of one passes no doubt on to the names it is made from.

`shop_cases.rb` holds 44 forms for `bin/probe`, 3 of them right ones. In the others a method gives a list to the parameters, or to a call on them, and changes it there. Rails copies an Array and a Hash that it takes, so most forms are harmless with those; it keeps a Set as it is, and with `SET=1` 40 forms change the list. No form gave a wrong type: each call that takes the list counts as one that may change it.
