- A type that you write for a class of your own in `lib/` no longer takes types away from every model's relations.
  A signature for a class with its own `each` and `size` made `Order.all.each` and `Order.all.size` untyped, since sigfactory took the class for one of a library that the relation might inherit from.
