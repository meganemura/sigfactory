# A store behind Rails.cache

The cache accessor can expose any object supplied by configuration.
Checking only the reader's owner would type a non-store as a Store.
Inspect the slot after boot without calling the getter, require a Store,
and check the actual reader and the visible writers. A checked cache=
call or a possible late replacement withdraws the signature. Code
outside the checked sources must preserve the booted invariant.

The singleton accessor is declared inside class << self. The contract
builder follows that scope and keeps the expansion and late-definition
guard on the reader. Active Record checks cache versioning lazily, so
the non-Store control implements supports_cache_versioning?. This lets
Rails finish booting and tests a genuine absence of type evidence.

On Writebook with Ruby 3.4.10, Rails 8.2.0.alpha, SQLite test, body
inference enabled and no collection, changing only the generated cache
reader from untyped to ActiveSupport::Cache::Store raised Scarp's typed
calls from 2,366 to 2,368 out of 3,322 across 117 app/lib files.
No locations lost their type and diagnostics were unchanged. The
comparison holds other signatures fixed on the Contracts branch.
It does not measure the combined effect with other library contracts.

Run test/application_cache_test.rb and bin/probe --base 23bef828
test/probes/application-cache. The latter compares the replacement
writer with both checkers. Further evaluation should check custom
store methods and the block arity of fetch on the target apps.
