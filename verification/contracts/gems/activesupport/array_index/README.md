# Index an Array by a block

Active Support stores each element under the key the block gives it. Only
Array is covered because arbitrary Enumerable implementations can yield
different arguments. Ruby handles break separately from a normal return.
The call without a block stays untyped. The first overload also covers
an unknown block argument which could be nil.
