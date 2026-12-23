# What a controller's `helpers`, and `super` in three library methods, give

## A controller's `helpers`

It is a view made from the modules that the controller holds when it is first asked. A type taken from the booted app stands where nothing gives the controller another module, or its module another body, once the app runs.

1. `helper`, `helper_method`, and `helper_attr` each write to that module. The boot has seen the call only where it is a statement that ran while the class body was read: directly in the body, or in an `included` block of a module that the boot mixed in.
2. Everywhere else the call may come later, with or without a receiver: in a def, in a class method, in a block of `class_eval`, `instance_exec`, or `Class.new(CardsController)`, or by a name in `send`, `public_send`, or `method`. `CardsController.helper_method(:badge)` in another class is the same.
3. On the class there is no controller behind the view, so a variable is nil, and a name of `helper_method` answers what the view itself answers.

4. A concern that the boot mixed into one controller may be mixed into another by a file the boot never loaded, such as a test. The reading does not see that mixin. No form found gives a wrong type by it: a method of the same name in a module that a booted view holds takes the type away on its own.

## A result that ends in `!`

`!value` calls the method `!`. It is `true` or `false` where no code gives an object another `!`. The body of `scrub_attribute?` asks `!` of what `include?` of a list gives, and the app may write that list. So the type depends on `BasicObject#!`, the way the result of `@data << conf` depends on `Array#<<`.

## `add_data` of a plotted graph

It ends in `@data << conf`, or gives nil for no data. The type goes away for each of 17 ways to give the method, the variable, its list, or `Array#<<` another body, and stays for a plain graph and for a subclass that touches none of them.

## Files

- `helpers_shop_cases.rb`, `scrub_shop_cases.rb`, `graph_shop_cases.rb`: one booted shop per form. Each needs `ONLY` (a name in `FORMS`) and `BASE` (the checkout whose shop is copied). A control must have its type, else the other forms say nothing.
- `hook_texts.rb`: which calls in the block of `ActiveSupport.on_load` count as run at boot, asked of the reading itself.
- `values.rb`: what Rails gives for the late forms.
