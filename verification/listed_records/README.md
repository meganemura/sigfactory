# A list handed to a call that makes records

`Coupon.create(rows)` gives a list where `rows` is a list, and a record where it is a hash.

`shop_cases.rb`: 41 ways by which a list reaches `create`, `create!`, `build`, `new` or `update`, on the class, a relation and an association, and seven calls with a hash that must keep the record's type. All run in one booted shop. `CLOSING=1` runs the form that takes the types of all, `public_send` of a name that the text does not give.

`kept_shop_cases.rb`: where the list goes next: a variable, an argument, a block, a list, a hash, a writer. Twelve classes, and one that is given a hash.

At 38e58784b none of either file is wrong. The class given a hash keeps `Coupon`, and six of the seven right calls keep `Coupon & Coupon::_Unsaved`. The seventh, `create({ code: "a" }.merge(code: "b"))`, is untyped.
