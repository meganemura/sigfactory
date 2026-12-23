# When every value answers `nil?` and its like with true or false

Nine names (`!`, `!=`, `equal?`, `is_a?`, `kind_of?`, `instance_of?`, `nil?`, `present?`, `blank?`) may be typed on a value with no type only where each body that can answer was read. These are the conditions, with the forms that break each.

1. **A class may have two bodies of a name.** A prepended `def nil? = super` runs the class's own body, which `instance_method` does not give. The walk has to go on by `super_method`.
2. **A body that was read by hand stands on what it calls.** `String#blank?` calls `empty?`, which a class below String may answer with a number, and `TimeWithZone#is_a?` calls `==` of the class it is handed. `raise` and `send` in a body may be methods of the app too.
3. **A loaded file still runs its methods later.** `Class.new(BasicObject) { ... }` in a method makes its class after the boot, and so does a class of a script below a proxy that the process or a library holds, though its text names no `BasicObject`.
4. **Data may name a method.** An OpenStruct defines a method for each key it is given, and `define_singleton_method(name)` takes any name. The value with no type may be the app's own, for which no premise is made.
5. **A library's object comes by more ways than its call.** An event of Active Record holds its transaction in `payload[:transaction]`, `send(:transaction)` yields it, `"Vips::Image".constantize` gives the class, and `instance_eval` hands the object on as self.
6. **A template is code of the app.** What its compiled text holds counts like a text.

- `shop_cases.rb`: the forms in a booted shop, in the form of bin/probe. Run them with Steep.
- `texts.rb CHECKOUT SHOP`: the rule on the texts alone, a few seconds.
- `values.rb`: what Ruby gives for each form, by `rails runner`.
