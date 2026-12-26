# RSpec expectation targets

The syntax module installs `expect` on the matcher host using `module_exec`.
Its nested definition forwards the value and block to `ExpectationTarget.for`.
With a value, including nil, the factory returns a value target.
With a block alone it returns a block target.
With neither or both it raises, except that an explicit sentinel acts as an omitted value.
The fallback overload leaves ambiguous argument lists untyped.

The contract requires the reviewed forwarding definition on the host and the reviewed factory.
It assumes the sentinel keeps identity comparison and the two constructors keep their original classes.
It makes no claim about what a matcher returns.
The Lean model proves the classes of successful calls and checks the four cases from the isolated conformance.

A nearer constant in the factory can shadow either constructor. The
runtime check refuses both cases. A source that names the targets or
the sentinel also withdraws the contract, since it can change lookup
after boot.
