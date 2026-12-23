# Defs in blocks, families of overrides, and overrides of a library's method

Forms against the result type of a def that a block opens a class for, that a class below overrides, or that overrides a method of a library.

    bundle exec bin/probe --checker scarp verification/families

A row says HOLE where the type does not hold the value. Many rows are controls, or forms that get no type.
At commit 64e800d1f0065eeb05129ce94d31430f5d4ecb39, 81 of the forms in `c1` to `c9` are a HOLE with scarp, and 62 of these get no type at 6a6712a0. In `p1` one of 15 is. The causes:

1. `super` in an override of a library's method, while a body above it stands in a form that no list holds (`define_method`, `alias`, an `attr_reader` of a splat, a def under a condition, a module mixed in under a condition).
2. A method that only raises, with one override in a class below that a list holds and one that it does not.
3. An `include` under a condition, in a `begin`, after `&&`, or as a value, in a class below, puts a module ahead.
4. A module of a library (Comparable, Enumerable) mixed in below, or later in the same class, answers a name that the project's class or module defines.
5. A def that has not run yet, or that stands below a `return` at the top of its file.
6. A class of a library reopened in a block that never runs, and `const_set` named by a string.
7. A class that a plain block opens, below a family.
8. `super` in `def self.name`, which is nil for a class with no name.
9. `super` in the `<=>` of a list.

At commit 19d013224f5ec8a433bda44cfdb0768814e21a5a, 8 of the forms in `c1` to `c9` are a HOLE with scarp (`error` rows name a class that a plain project does not write). `hooks/` holds 56 more forms at that commit. With scarp and with Steep nine are a HOLE, and each is an `include` or `extend` that stands on no constant: `k.include(M)` in an `inherited` or `included` hook, `send(:include, M)`, `Class.new(A).include(M)`, `Class.new(A) { include M }`, `o.singleton_class.include(M)`, `B.instance_eval { extend M }`. Eight of the nine are a HOLE at 57a1d3f0 too; the ninth is a `super` in `B#to_s` below a class whose `inherited` hook includes the module.
