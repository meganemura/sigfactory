# Forms against a type for `tag` and its elements

Each file sets `SHOP`, so `bin/probe` runs its cases in one booted copy of the shop:

    bundle exec bin/probe <this folder>

A row says HOLE where the type of a helper that calls `tag` or `content_tag` does not hold its value. The rows named `two` are controls and are right.
At commit 85bf2f4c4e48622c6cf60f6084b9ed188ab69f9d Steep and scarp together give 110 HOLE and 22 ok. `ruby_values.rb` runs the same forms on Action View alone.

- 10 to 13: `@tag_builder` is written through a view's assigns, with no instance variable in the text.
- 57, 58, 80, 84, 86, 8a: the helper runs on an object of the app that answers `tag` itself, by `delegate :tag` or by a def.
- 7i: an element made private after the boot, with a `method_missing` of the app.

At commit 0fc602aa62f9e10155fb5a62c14d6810f6bcab89 no form above keeps a wrong type, with scarp and with Steep. The rows that `bin/probe` still prints as HOLE state a value that the call does not give: in a booted shop `safe` is a SafeBuffer everywhere, `note` is one in 58, 7i, and 84 and raises in 57, 86, and 8a, and `bare` and `named` in 7i are a TagBuilder and a SafeBuffer.

`own_tag/` holds 50 more forms at that commit, one shop each. `RUN` in a file is the expression that shows the value in a booted shop.

- `n` and `o`: who else may answer `tag` for a helper. `o0` is the control. In `n6` the class stands in `RUN` alone, so no text of the app holds it, and it does not count.
- `m`: an element that a computed name makes private. The replacement of a library's method is hidden there, which is a stated premise, so these do not count.
- `q`: a class made while the app runs. `q1` and `n8` are a HOLE: `Class.new do include MoneyHelper; def tag ... end` in a def, with no superclass. With a superclass, as in `q2`, the type is withheld.
- `p1`: the form of `q1` on `content_tag` and `link_to`, which is a HOLE on main at 6a6712a0 too.
