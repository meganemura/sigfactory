# Who stands behind a model's record interface

`%a{implemented_by: ::Coupon}` on `Coupon::_Record` tells a rename tool that no other object runs the methods of a concern that takes the interface as self.

`forms.rb`: 12 small shops, in most of which code outside the model gives the concern to another object. `run.rb` writes the signatures of each and prints whether the line stands.

    APP=<a shop> CHECKOUT=<sigfactory> bundle exec ruby run.rb

At 72664fcac the line stands for the model alone and for a class below it, which is right, and in one shop where it is wrong: `Zpriced.instance_method(:zcode).bind_call(Zplain.new)`. In the other nine it is gone, or the concern has no such interface.
