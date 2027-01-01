# Skipping preloading

Active Record 8.1.4.1 ends `QueryMethods#skip_preloading!` with `self`.
The setter may raise. When it returns, its value is discarded and any
block supplied to the method is ignored.

Only the QueryMethods definition gets the contract. CollectionProxy
delegates to its scope and can return an association relation distinct
from the proxy. Its own declaration stays untyped. A structural interface
with the same method name gives no evidence of this implementation.
The certificate checks the shipped type and the observed identities on a
fresh relation, a repeat call, an association relation and a proxy.
