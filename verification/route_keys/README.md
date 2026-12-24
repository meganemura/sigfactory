# The String of a route's key

A rule types `params[:id]` as a String where every route gives `:id`, and no text of the app names the parameters other than to read them. These forms put another value there by a way that the rule does not count.

- `pure.rb` asks `RequestWrites` about 40 texts with no boot, and prints the ones that it lets through.
- `shops.rb` writes 24 shop cases, one a form, for `bin/probe --checker scarp s`. The probe prints HOLE for each typed form, also for the two controls, since each states `:odd`.
- `real.rb` runs a form in a copy of the shop and prints what the read gives.

At commit 1485ecb9f all 40 texts are let through. In the shop, 20 forms are written ::String and give an Integer, an Array, true, or nil (all but the two controls and the two below). `alias_body` and `list_body` are held there by the reading of the controllers' own files.

- `reads.rb` calls each name of `RequestWrites::READS` on Parameters, a Hash, and a HashWithIndifferentAccess, with a block and without one. None gives the object itself, and changing what it gives never changes the key.

## At commit a01e31231

`pure.rb` lets two texts through, both a render outside a request; the one that was run in the shop is untyped there. `more_ways.rb` has 47 more texts, and `more_shops.rb` writes the shops of 17 of them and two controls. Nine are written `::String` and give another value:

- `GoodsController.public_send(:action, :show)`, and `%i[show].map(&GoodsController.method(:action))`: an Array, by an env of no route.
- `request.instance_variable_set(:@env, other)`: nil.
- In a controller test: `get "#{:show}"` and `get show_path` with `def show_path = :show`, taken for a path (Array); a `picked` that a reader or a module of `app/` answers in this test, while another test defines the name with a String (Array); `Row.new([1, 2]).id` of a Struct (Array); `true.to_param` (true).

The types stay away, as they must, where the class of the parameters or of the query gets a module through `.class`, `const_get`, or `constantize`. `mapper`, `eval_block`, and `draw_local` gave no wrong value in the shop, so they prove nothing.
