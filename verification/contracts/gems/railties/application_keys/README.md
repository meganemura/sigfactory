# Application keys

What `Rails.application.key_generator`, `generate_key`, and `Rails.application.message_verifier(name)` give: an `ActiveSupport::CachingKeyGenerator`, a `String`, and an `ActiveSupport::MessageVerifier`.
A def that ends with a key, or a variable that keeps one, then has a type.
What a verifier gives for a message (`verify`, `verified`) stays untyped, since the message decides it.

## What it stands on

- `Rails::Application#key_generator` keeps one generator for each secret, which it makes itself over a `KeyGenerator`.
- `CachingKeyGenerator#generate_key` keeps each key, and `KeyGenerator#generate_key` gives the String that OpenSSL derives.
- `message_verifier(name)` reads `message_verifiers[name]`. `RotationCoordinator#[]` keeps what `build` makes, and `fall_back_to` gives the verifier it is called on.

## Why it is right

`ApplicationKeys.lean` models a table that one def reads with `table[key] ||= made`. `keep_gives_what_the_def_makes` and `reads_keep_the_table_good` say that every read, in any order, gives an object the def makes, where nothing else writes the table. `a_write_breaks_it` shows that the condition is needed.

## Where the type goes

- A file of the app calls `message_verifiers`: the table it gives takes any object with `[]=`. Only `message_verifier` loses its type.
- A file of the app names `CachingKeyGenerator`: one made over an object of the app gives the keys of that object. Only `generate_key` loses its type.
- A class of the app answers one of the methods first, or another class stands under one of the names.

## What it assumes

Only the application's own defs put a key generator or a verifier in the tables they keep.
