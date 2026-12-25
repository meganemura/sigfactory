# A list handed to a call that makes records

`Coupon.create(rows)` gives a list where `rows` is a list, and a record where it is a hash.

`shop_cases.rb`: 41 ways by which a list reaches `create`, `create!`, `build`, `new` or `update`, on the class, a relation and an association, and seven calls with a hash that must keep the record's type. All run in one booted shop. `CLOSING=1` runs the form that takes the types of all, `public_send` of a name that the text does not give.

`kept_shop_cases.rb`: where the list goes next: a variable, an argument, a block, a list, a hash, a writer. Twelve classes, and one that is given a hash.

At 38e58784b none of either file is wrong. The class given a hash keeps `Coupon`, and six of the seven right calls keep `Coupon & Coupon::_Unsaved`. The seventh, `create({ code: "a" }.merge(code: "b"))`, is untyped.

`merged_shop_cases.rb`: `create(attrs.merge(code: "a"))` where the receiver's `merge` gives a list, 25 ways, one in a shop at a time (`ONLY=mb`), and two right calls. At 90dffdd98 the right ones keep the record's type, and four ways are wrong, all of one cause: a definition whose name the text computes (`Array.define_method(%w[mer ge].join)`, or a name that is a parameter) does not count for the receiver's class.

`asked_shop_cases.rb`: `create(attrs).tap(&:code)`, which makes one record where no Array answers `code`: 24 ways to give an Array the name, 26 ways for the list to leave the call, and three right ones. `asked_groups.rb` hands the forms of both files to `verification/constant_elements/shop_groups.rb`, several in a shop where they do not disturb each other; `create` must run with no columns given, so the app's `coupons` needs a default for `code` and `percent`. At 72e51c966 the right ones keep the record's type and two are wrong: `tap { |made| made.code((return made if true)) }`, and the same with `next`. Ruby runs the arguments of a call before it looks for the method, so the list leaves before it is asked.

At 0410c5f64 no form of `asked_groups.rb` lets the list out, the calls that hand a value back out of the block among them, but for two new ones: a list whose own `collect` is not Array's (`dt`, `du`), since `create(list)` gives what `list.collect` gives. The forms `da` to `ds` mix a method into Array, or define it there, after the boot. The right ones keep their types.
