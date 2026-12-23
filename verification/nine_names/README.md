# When every value answers `nil?` and its like with true or false

Nine names (`!`, `!=`, `equal?`, `is_a?`, `kind_of?`, `instance_of?`, `nil?`, `present?`, `blank?`) may be typed on a value with no type only where each body that can answer was read. These are the conditions, with the forms that break each.

1. **A class may have two bodies of a name.** A prepended `def nil? = super` runs the class's own body, which `instance_method` does not give. The walk has to go on by `super_method`.
2. **A body that was read by hand stands on what it calls.** `String#blank?` calls `empty?`, which a class below String may answer with a number, and `TimeWithZone#is_a?` calls `==` of the class it is handed. `raise` and `send` in a body may be methods of the app too.
3. **A loaded file still runs its methods later.** `Class.new(BasicObject) { ... }` in a method makes its class after the boot, and so does a class of a script below a proxy that the process or a library holds, though its text names no `BasicObject`.
4. **Data may name a method.** An OpenStruct defines a method for each key it is given, and `define_singleton_method(name)` takes any name. The value with no type may be the app's own, for which no premise is made.
5. **A library's object comes by more ways than its call.** An event of Active Record holds its transaction in `payload[:transaction]`, `send(:transaction)` yields it, `"Vips::Image".constantize` gives the class, and `instance_eval` hands the object on as self.
6. **A template is code of the app.** What its compiled text holds counts like a text.

7. **What a text does not show counts, whichever node hides it.** An event's name in a local (`%w[sql.active_record ...].each { |name| subscribe(name) { ... } }`) and its handler in a constant (`subscribe("sql.active_record", QueryLog)`) hand on the same payload as a written name and a block.
8. **An OpenStruct is written by any call that reaches `[]=`.** `row.send(:[]=, name, 3)` writes a name in hand, and a text of YAML makes one with no constant in the app. A variable is a Hash by its place in the code, never by its name alone.
9. **A send on self can define too.** `send(kind, name) { 3 }` in an instance method runs `define_singleton_method`, and `:"#{name}?"` can end in any question that is asked.
10. **A library's macro defines what it is handed.** `Data.define(*names)`, `scope(name, ...)`, and their like take a name from data as `define_method` does.

- `shop_cases.rb`: the forms in a booted shop, in the form of bin/probe. Run them with Steep.
- `second_shop_cases.rb`: the forms of 7 to 10.
- `texts.rb CHECKOUT SHOP`: the rule on the texts alone, a few seconds.
- `values.rb`: what Ruby gives for each form, by `rails runner`. `FILE=second_shop_cases.rb` picks the other file.

## Third round

`third_shop_cases.rb` holds 14 forms, and a control, where a name in hand goes
to a library's method that defines one by it (`scope(name, body)`,
`Data.define(*names)`) while the texts look as if another method answered.

11. A def answers first only on the class that has it. The last part of a name
    is not enough: `Coupon::Crate.scope` says nothing of `Crate.scope`, and
    `Coupon::Data.define` nothing of `Data.define`.
12. Where self may be the class or one of its objects, as in a block, a def
    shows that the library's method is out of reach only when both sides have
    one. A block that `class_eval` runs has another class for self, and no def
    around it answers there.
