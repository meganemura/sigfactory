# Request host and port

Action Dispatch interpolates the host and port suffix into one String.
The contract only covers the reviewed URL module method. Rack's own
method of the same name takes an optional argument and keeps its type.

The conformance checks dispatch on a Rails request, a default port,
a nondefault port and an IPv6 host. The method ignores a block.
Lean checks the length of the concatenation for arbitrary converted
components and compares the three observed results and the written type.
No claim depends on trusting a host header or validating its contents.
