# Temporary constants

In Active Support 8.1.4.1 both branches of `stub_const` end their protected
body with a bare `yield`. The existing binding is restored in one ensure
clause and a temporary binding removed in the other. Ruby discards each
cleanup result. A failed setup, missing block or failed cleanup can raise.

The gem relates the normal result to the block's type. The optional block
also admits forwarding a possibly absent block. The contract makes no
claim about the type of a reference to the constant inside the block.
The conformance uses fresh anonymous modules and compares by identity.
