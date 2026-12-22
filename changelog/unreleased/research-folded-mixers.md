### Fixed

- A module that the app mixes in by handing a mixer's name to another call, as `[Coupon, Loud].reduce(:extend)`, `each_with_object(Loud, &:extend)`, or `Coupon.try(:extend, Loud)` do, now takes the types of the library's methods it may replace away. sigfactory read only a direct call and a `send`.
