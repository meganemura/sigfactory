# Request base URL

Rack's `Request::Helpers#base_url` returns a String on normal completion.
The method takes no arguments and ignores a block. It tries the server
authority if the first host lookup fails. Neither lookup determines the
return class because the final expression interpolates both components.

The contract covers dispatch to the reviewed Rack body. It makes no claim
that arbitrary headers form a valid URL or that lookup always succeeds.
Lean checks the separator length for arbitrary converted components and
compares the two observed origins and written return type. The Shop probe
uses an Action Dispatch request, which supplies its own host lookup.
