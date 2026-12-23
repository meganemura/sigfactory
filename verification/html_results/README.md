# What Action View's HTML helpers give, and what a type on it changes

A rule on paper gives `link_to`, `content_tag`, `tag("br")`, `image_tag`, `button_to`, `form_with`, `raw`, `safe_join`, `String#html_safe`, and the elements of the tag builder the type `ActiveSupport::SafeBuffer`, and `tag` with no name the type `TagBuilder`.

**The result holds.** `helpers.rb` calls them with about fifty values at each place, with and without a block, on Rails 8.1.4.1. In four seeds about 90,000 calls returned. Every one gave a SafeBuffer, or a TagBuilder for `tag` with no name or nil, but where a String subclass has its own `html_safe`: called on one, or `raw(x)` where `x.to_s` gives one.

So `raw` needs no premise that `to_s` gives a String. Anything else has no `html_safe` and raises. What it needs is that no class of the app below String defines `html_safe`. The booted app shows that, as it shows who defines `content_tag`.

**What changes is the code after the call.** A value that was untyped is checked now. The first three points below each gave a false finding in a copy of the shop where the types were written by hand. The fourth is a condition on where the type may stand.

1. **SafeBuffer takes nil where String does not.** `content_tag(:p, text) + icon`, with `icon` nil where a condition does not hold, runs: `+`, `<<`, and `concat` skip nil. String's signature refuses it. `buffer_methods.rb` runs each method that SafeBuffer writes itself beside String's:
   - `+` takes nil and an Integer too, `<<` and `concat` take nil, and `safe_concat` is SafeBuffer's own;
   - `concat` and `prepend` take one value, not any number, and `%` refuses nil;
   - `+`, `*`, `%`, `chr`, `insert`, `replace`, `prepend`, `[]`, and `slice` give a SafeBuffer, `[]`, `slice`, `slice!`, and the methods with `!` may give nil as String's do, and `capitalize`, `strip`, `gsub`, and the others that may break the markup give a plain String.
2. **A TagBuilder answers every name.** `tag.turbo_frame`, `tag.my_element` go through its `method_missing`. sigfactory declares the names that the checked Ruby files call on a bare `tag`. It reads none from a template, and none that go through a variable (`builder = tag; builder.my_part`), another receiver (`view.tag.my_part`), or a block's parameter. A list of names will always miss some. The condition: no line says that a TagBuilder lacks a method.
3. **`tag` is the name of a local.** `render @tags` gives `_tag.html.erb` a local `tag`. sigfactory reads a bare name of a partial as the view's method where the view answers it, so `tag.total` is a call on the TagBuilder, and `tag.title`, an element, gets the type SafeBuffer while it is a column. See [the section on such locals](../partial_locals/README.md#a-local-with-the-name-of-a-method-of-the-view). Until that holds, `tag` with no argument stays untyped in a partial without strict locals.
4. **The object that calls is not always a view.** A class of the app that includes `UrlHelper` or `TagHelper` may have its own `content_tag` or `tag`, and `helper_method :tag` in a controller puts a method of that name into the module its views mix in. Both are ahead of the library's def, so ask them of every class and module that holds the helpers, not of the view classes alone.

```bash
cd <a booted copy of test/fixture/shop>
SEED=1 COUNT=150000 RAILS_ENV=test bin/rails runner <checkout>/verification/html_results/helpers.rb
RAILS_ENV=test bin/rails runner <checkout>/verification/html_results/buffer_methods.rb
```

## The built contract at f26d8c4ce

`typical_code.rb` holds 100 ordinary helper bodies around these calls and 8 with a misspelled method, each run through a view of the shop, on Rails 8.1.4.1 with inference on.

| | main 89a7d7637 | with the contract |
| --- | --- | --- |
| bodies that run and are refused | 2 | 4 |
| misspelled methods that are reported | 0 | 8 |

The two new refusals are one form: a list or a Hash whose literal starts with a helper's result, and that takes a plain String later.

```ruby
parts = [content_tag(:p, text)]
parts << "or"       # Cannot pass a value of type `String` as an argument of type `SafeBuffer`
safe_join(parts)
```

The checker fixes the element type at the literal, as it does for `[1] << "a"` on main.
A SafeBuffer makes it more likely here, since a String beside it is what a helper joins.
The first two refusals of main (`[].map { ... }.reduce(:+) || ""`, `kept = []`) stand without the contract.

```bash
BUNDLE_GEMFILE=<checkout>/Gemfile SIGFACTORY=<checkout> SHOP=<booted shop> \
  bundle exec ruby typical_code.rb <new folder>
```
