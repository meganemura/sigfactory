# Source boundaries

Run from the repository root with the isolated bundle installed.

```sh
BUNDLE_GEMFILE=$PWD/verification/architecture/Gemfile bundle exec ruby verification/architecture/check.rb
```

ArchSpec checks constant references. Its diagnostics list unresolved
references and dynamic features. The companion Prism pass checks direct
load calls and statically named loader references. Acquiring a loader
through a method object or an alias requires review because subsequent
calls may be outside this file. Ordinary method arguments such as hash
keys do not select a method.

The pass recognizes literal strings, simple grouping, literal splats
and selected wrappers. It does not execute Ruby, propagate variable
assignments, resolve symlinks in load paths, or determine which actual
file a modified load path selects. Dynamically computed selectors,
runtime patches and evaluated strings can introduce other dependencies.
The standalone compiler example also runs from a separate directory in
CI. The controls exercise individual violations and ordinary uses.

A literal path naming a prohibited component counts as a source
reference even when passed through an unfamiliar dispatch API or
stored in a table. The check considers project-root and file-relative
paths. This conservative rule may flag a path mentioned as data.

Generated Ruby has a narrower call vocabulary than the hand-written
library. The checker permits the emitter's primitives, record readers
and calls to generated singleton methods. It flags aliases, reflection
and unfamiliar calls for review, even when they might be harmless.
