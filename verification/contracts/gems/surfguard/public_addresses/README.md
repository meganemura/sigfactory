# Public addresses

What Surfguard says of a host, a URL, or an address: `Surfguard.resolve_public_ips("example.com")`, `Surfguard.blocked_address?("10.0.0.1")`.

## What the gem ships

- `Surfguard#resolve_public_ips` gets `(untyped host, ?policy: untyped) -> ::Array[::String]`. A host it cannot read gives an empty list.
- `Surfguard#resolve_public_ip` gets `(untyped url, ?policy: untyped) -> ::String?`.
- `Surfguard#resolvable_public_ip?` and `Surfguard#blocked_address?` give `bool`.

`Surfguard` extends itself, so the methods of the module are also the ones that `Surfguard.resolve_public_ips` calls.
The parameters stay untyped, since each method answers for any value: one that is no String and no address is malformed.

## What it stands on

- The bodies in `by:` of each type. Whatever the resolver gives, `copy_ipaddr` makes a new `IPAddr` of it or raises, and the text of an address is `IPAddr#to_s`.
- `public_addresses_conformance.rb` runs on the archives, with a resolver of its own in place of the network's. It asks for the addresses of a public, a private, and a malformed host and of one with both families, and whether ten kinds of address are refused.

## What Lean proves

`PublicAddresses.lean` takes an address as any type with a text, a family, and whether it is refused.

- `each_is_the_text_of_an_address`: each element of the list is the text of an address that the resolver gave.
- `no_refused_address`: no refused address is given.
- `listsAgree_sound` and `answersAgree_sound`: the checkers that `certify` asks about one run hold that each list held Strings alone and each answer was true or false.

## What it assumes

- No file of the application gives the methods that this contract reads, or Ruby's `IPAddr`, another body.
