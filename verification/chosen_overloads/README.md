# A call whose overload an untyped value chose

`x.nil? ? 1 : P.new.load(x)`: the checker takes the first overload of `load`, which gives an Integer, and the call gives a String.

`cases.rb`: 44 ways to join such a call with a literal, or to hand its value on, and a right one. At 72664fcac none is wrong, and the right one keeps Integer.
