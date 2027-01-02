# Zip files

What `Zip::File.open` of rubyzip gives, as in `Zip::File.open(path)`.

## What the gem ships

- With no block, `Zip::File.open` gives `::Zip::File`.
- With a block, the block takes a `::Zip::File` and the call gives what the block gives.

`Zip::File#entries` stays untyped. Ruby's `Forwardable` makes that method, so its source location is a line of Ruby's own library, which no `defined_by:` can name. Its elements are not all `Zip::Entry` either: `get_output_stream` adds a `Zip::StreamableStream`, which is a delegator.

## What it stands on

- `open` makes the archive with `::Zip::File.new`, returns it where `block_given?` is false, and else ends with `yield zf`. The `ensure` that closes the archive does not change that value.
- The type goes where a text of the application defines a `block_given?`, on any class.
- `zip_files_conformance.rb` runs on the archives. It makes an archive, reads it again, tries a missing and a damaged one, and opens it with a block.

## What Lean proves

- `plain_is_an_archive`: with no block the call gives the archive that was made.
- `block_gives_its_value`: with a block the call gives what the block gives for that archive.
- `agrees_sound`: the checker that `certify` asks about one run holds each answer to the model.

## What it assumes

- No file of the application gives `Zip::File.open` or `Zip::File.new` another body.
