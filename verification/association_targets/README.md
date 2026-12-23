# A parameter that goes to a belongs_to

`AssociationWrites` gives a parameter the class of an association where every run hands it to the association's writer, since Active Record raises for any other value but nil and false. `forms.rb` has 72 ways to do that, each with models of its own on the shop's tables. It runs each with 13 or 14 values in the booted shop, and compares the values that come back with the class that sigfactory writes.

```bash
SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby verification/association_targets/forms.rb APP
```

Some forms take the rule away for the whole app and hide the others, so run them in groups with ONLY, as the head of the file says: the call shapes, the models below, the macros, the bodies in between. APP is a new folder for each run.

On f1ab6b134 (scarp) 6 forms get a class that does not hold. They have three causes.

1. **A model below declares the association again** (4 forms).

   ```ruby
   class Order < ApplicationRecord
     belongs_to :customer
     def self.give(x) = new(customer: x)      # (::Customer | false)? is written
   end
   class GiftOrder < Order
     belongs_to :customer, class_name: "Coupon", foreign_key: :coupon_id
   end
   GiftOrder.give(Coupon.first!)              # comes back
   ```

   The same holds where it is polymorphic below, or a has_one, and for `self.customer = x` in an instance method.
2. **A macro of Rails writes the writer** (1 form). `composed_of :customer` after `belongs_to :customer` defines `customer=` on the model itself. The text shows no definition of that name, since the reader of definitions does not know the macro.
3. **An object that answers `is_a?` for another one** (1 form). `ActiveSupport::Deprecation::DeprecatedObjectProxy.new(customer, ...)` comes back, and no text says BasicObject.

One question to the booted app closes the first two: who answers `customer=` on the model and on each model below it. The rule stands where that is the method which Active Record wrote for a belongs_to of the same class.

For the third, the booted app can list the classes whose objects do not have Kernel's own `is_a?`. In Active Support these are the deprecation proxies and OptionMerger, which `with_options` hands to its block. A text that names one takes the rule away.

The other forms hold or get no class: splats and doubled keys, a return or a throw beside the value, rescues, blocks that never run, a writer that the model gets in another way, the methods in between that the app replaces, and an `is_a?` written in the app. One of the 72, a class of the app below `ActiveSupport::ProxyObject`, does not boot, since Rails 8.1 has no such class any more.
