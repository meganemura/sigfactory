# Lean to Ruby

With Ruby 3.4 or later and the Lean version in `lean-toolchain`, run
`ruby test.rb` from this directory. The test compiles the example, reads
the base LCNF declarations from the Lean environment, writes a temporary
Ruby module and compares it to Lean on the same inputs.

Pass a source file and fully qualified roots to `LeanToRuby.extract`,
then the scope, type layouts and declarations to `LeanToRuby::Graph.new`.
Pass a module name to `generate` on that graph.
The example supports natural subtraction and division, literal strings
and Boolean branches. Inputs must have the declared Lean types, including
nonnegative integers for Nat. Unsupported instructions raise an exception.
The emitter and its mappings are outside the Lean proof.
