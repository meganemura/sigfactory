# Forms against a type for `tag` and its elements

Each file sets `SHOP`, so `bin/probe` runs its cases in one booted copy of the shop:

    bundle exec bin/probe <this folder>

A row says HOLE where the type of a helper that calls `tag` or `content_tag` does not hold its value. The rows named `two` are controls and are right.
At commit 85bf2f4c4e48622c6cf60f6084b9ed188ab69f9d Steep and scarp together give 110 HOLE and 22 ok. `ruby_values.rb` runs the same forms on Action View alone.

- 10 to 13: `@tag_builder` is written through a view's assigns, with no instance variable in the text.
- 57, 58, 80, 84, 86, 8a: the helper runs on an object of the app that answers `tag` itself, by `delegate :tag` or by a def.
- 7i: an element made private after the boot, with a `method_missing` of the app.
