# When a common name gives its type whoever answers it

`x.present?` may be typed with nothing known of `x` only where no body that answers it gives another kind of value. These are the conditions, with the forms that break each.

1. **A body stands on the names it ends with.** `def none? = zero?` gives what `zero?` gives, so when `zero?` loses its type, `none?` loses it too, and so does `in?`, whose body asks `include?`. The names have to be closed over these steps.
2. **A method made for missing names counts like one written out.** `delegate_missing_to :owner, allow_nil: true` gives nil.
3. **An object that answers any name is asked for common names too.** `Rails.configuration.x.page_size.to_i` is nil for a setting nobody set.
4. **A library is named by every library that hands its objects on.** Rails hands out Nokogiri's nodes, and `ImageProcessing::Vips` images of Vips. The lock knows which library depends on which.

- `shop_cases.rb`: the forms in a booted shop, in the form of bin/probe (`ONLY` picks one, `NAMES=1` lists them). Run them with Steep.
- `values.rb`: what Ruby gives for each form.
- `named.rb`: which texts count as naming a library.
