- Type `Zip::File.open` of rubyzip: a `Zip::File` with no block, and the
  block's value with one.
- Keep the types of the readers that `has_rich_text` makes where the
  model's signature lists the association that the macro declares. The
  reader gives a record that may be unsaved, since the first read builds
  one.
- Keep the types of a model's columns where a method calls
  `find_signed!` with a name of one, as in `purpose: :total`.
- Keep the type of a library's class method, such as
  `ActiveSupport::JSON.encode`, where a test class defines an instance
  method of the same name.
- Type the reader that `has_one_attached` makes as
  `ActiveStorage::Attached::One`.
