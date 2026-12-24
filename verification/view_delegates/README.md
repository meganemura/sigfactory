# A delegate to a view

A class of the app hands a name on to the helper that made it, as `delegate :amount, :link_to, to: :view` does. The rule under test gives the delegate the type of what the view answers. `forms.rb` holds each form for up to four names: `link_to` of Rails (`linked`), `tag` (`built`), a named route (`reached`) and a helper of the app (`counted`).

- Real values, in a booted copy of the shop: `bin/rails runner real.rb`. The form of the helper's own test needs `RAILS_ENV=test` and a test object, which `real.rb` does not make.
- The type written: `FORMS=<this folder> ONLY=<name without its last word> bundle exec bin/probe --checker scarp <a folder with p_cases.rb>`, one form a shop. Each states `:odd`, so HOLE means that a type was written.

At commit b0ab780be:

- Wrong through this rule alone: `counted` is `::String` and gives 1 where a mailer calls `helper_method :amount` or `helper :order_line` in a method, after the boot.
- Wrong also for the same call written in the helper itself, which this rule does not touch: `link_to` after such a late `helper_method`, `link_to` and `order_url` in a test of the helper that delegates them, and the URL of a `direct` route where a helper defines `full_url_for`.
- Untyped: an extend with the module's own `self` or with the module found by its file's name, a holder with `method_missing`, one below `Struct.new` or `SimpleDelegator`, a module of delegates that extends the view.
- Right: `tag` with arguments that a splat or a hash hides is untyped, and `link_to` with a block keeps SafeBuffer.
