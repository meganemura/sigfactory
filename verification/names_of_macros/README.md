# A concern's class method whose name a macro gives too

`class_methods { def draft = 7 }` and `enum :state, { draft: "a" }` in one model: Ruby runs the model's own. `more_macros.rb` has 19 ways for a second def of the name to stand nearer than the concern's: scopes of an enum, a scope in a loop, `delegated_type`, `cattr_accessor`, `define_singleton_method`, a module extended later.

At 7ef2062bd none is wrong but `singleton_class.alias_method :label, :name`, which is wrong on main as well.
