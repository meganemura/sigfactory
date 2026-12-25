# What a library adds to Ruby's own classes

The rule types a method that a library adds to a class of Ruby, as Active Support does to String, from the method's body.

The files are groups for `verification/constant_elements/shop_groups.rb`. `calls.rb` asks 280 calls with values at the edges (an empty string, an index past the end, no block, no element), and then 14 shops in which code replaces a part: a class below String, a module put ahead of String, Integer, Numeric, Array, or Set later, one object, a constant of Numeric, the app's own method at the boot. `more_calls.rb` asks 130 calls on objects of a class below the one that the type names (SafeBuffer, ArrayInquirer, HashWithIndifferentAccess, DateTime) and with blocks that give another class. `inner.rb` replaces one method that the body calls.

At df13ff2cc no type is wrong. 194 of the 280 calls and 91 of the 130 have a type. `4.megabytes`, `4.5.megabytes`, and `4.ordinalize` have none in this app, in the shop with nothing replaced too, so the forms say nothing of the methods of Numeric that are asked on Integer and Float.
