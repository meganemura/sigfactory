# What `new` and `create!` make

A hash of unknown keys that goes to a record which `Order.new` made does not reach the writers of a Box. `shop_cases.rb` has 16 ways in which it does: nested attributes, a delegated writer, `def self.new`, `becomes`, a block of `create!` that writes the local.

At 7bdad2b5b none is wrong by the rule. A private hook of Rails overridden to give another class (`def self.subclass_from_attributes(_) = Box`) is, and there `Order.new` has the wrong type on main too. Some forms hold the whole shop, so run them in small groups beside the control.
