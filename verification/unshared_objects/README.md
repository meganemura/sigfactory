# Ways an object that the app keeps to itself gets another value

The rule of `lib/sigfactory/unshared_objects.rb` types a public method's parameters from the calls that the texts show on the objects of a class that no text hands to a library.
Each form here is a small class whose method is called with 1 in sight, and once more with `:odd` in a way that the rule does not count.

    ruby forms.rb                      # writes s/, one shop a form
    ruby quick.rb s                    # from the checkout to test: which calls the rule counts, in seconds
    SHOP=<copy of the fixture shop> ruby real.rb s/*.rb   # the value in a booted shop
    ruby merge.rb m 9 s/a_*.rb s/d_*.rb  # many forms in one shop, each with names of its own
    bundle exec bin/probe --checker scarp --env SIGFACTORY_CLOSED_WORLD=1 --env SIGFACTORY_SEEN_CALLERS=1 --env SIGFACTORY_UNSHARED_OBJECTS=1 FILE

A form whose merged shop says untyped was not settled by that, since forms hide each other; one that says HOLE is.
`JSON.parse("null") || Kept.new` stands for a value whose type the checker lost. Where the checker knows the type, its own answer counts the call.
The controls: `a_control`, `a_control_module`, `i_control`, and `k_control` are typed `::Integer`, and that is right for them (bin/probe says HOLE there, since the file states `:odd`). `a_control_lost`, `d_op_plain`, and `e_const_object_control` are the same calls in a form the rule reads, and are untyped.

## At commit 47dd0de24a6674fc914e44e75038ef593d03b4b7 (Ruby 3.4.10, scarp)

Written `::Integer`, and Ruby gives `:odd`:

- `d_`, `m_attr_op`: an operator that writes (`total += line`, on a local, an instance, class or global variable, an attribute). The `+` is no call and the variable no read.
- `e_`: a method called through a constant that holds an object, that is another name of the class, or that names a class below; a module's `module_function`.
- `g_`, `o_`: an enumerator made with no block (`then`, `find`, `detect`, `to_enum(__method__)`), and a value that a block gives back to a `yield` through `each` of an enumerator.
- `g_partition`, `m_yield_pair`: `partition`, and `yield [1, kept]` to `|i, k|`.
- `h_`: a block handed on by a bare `super`, by `super()`, and by `(...)`.
- `i_`, `s_`: another body than the def that is read: a constant inside the class, a block that runs on another object, `class << Taker` or `class_eval` elsewhere, a concern's `included`, a refinement.
- `b_`: `Module.nesting`, `module_parent`, `module_parents`, an object that YAML builds, `ObjectSpace._id2ref`.
- `c_`: `composed_of :kept` and `validates :title, kept: true`, where Rails makes the name of the class of a symbol.
- `j_not_equal`, `q_assert_equal`: `!=` and `assert_equal` run the `==` of the app's own class.
- `m_demodulize`: `Outer.const_get(name.demodulize)`.
- `k_strings`, `k_nesting`: the class of an exception by `public_send("class")` or `Module.nesting`, then `public_send(:pick, :odd)`.
- `l_described`: `described_class` in a spec.
- `n_interface`, `n_interface_reader`: the receiver has an interface of the app's own RBS, so the checker's call reaches the interface and `Parameters.settle` counts it for nobody.

Untyped, as they must be: `j_sclass_*`, `j_below_unloaded`, `q_below_unloaded_test`, `m_const_twice`, `p_current`, `n_proc_sig`.

## One line that closes most of them

A trial on the same commit: `Parameters.settle` takes `loose = loose(method, by_name, names)`, as `decide_public` does, in place of the calls that the follower listed.
Each call of the name that the checker did not resolve then counts, wherever its object came from.
The controls keep `::Integer`. `b_`, `e_`, `g_`, `h_`, `i_`, `j_`, `l_`, `m_`, `n_`, `o_`, `q_`, and `s_` end in `untyped` or in a union that holds the value.
Still wrong with it: `d_` (`d_op_shift` shows it), `c_`, and `k_`. In the shop `d_` with `+` turns untyped by accident, since the shop itself has a `+` with an untyped value.

## At commit ea8b7f6b3b9cc5956526fe0eecf45d477d001667 (Ruby 3.4.10, scarp)

All 82 forms above end in `untyped` or in a union that holds the value, but for the controls.

`forms_second.rb` has 118 more. The follower gives most of them up by itself. 19 are written `::Integer` where Ruby gives `:odd`; each comes to the class, or to an object of it, by a way that the text spells in another form than a call, and then runs `public_send(*MSG)`:

- a lookup by a symbol, a send, a method object, or an alias: `l_map_constantize`, `l_try`, `l_then`, `l_const_get_send`, `l_const_get_method`, `l_inflector`, `l_alias`, `m_parent_other`
- a lookup of a library's own: `l_polymorphic`, `l_on_load`
- a question that gives classes or objects, by a symbol or a send: `l_subclasses_send`, `l_superclass`, `m_map_parent`, `v_receiver`, `l_receiver_send`
- data that a loader makes an object of: `l_yaml`, `l_marshal`
- a hook that is handed the class: `v_inherited`, `v_inherited_lib`

With the switch off, the four that were run (`l_map_constantize`, `m_map_parent`, `v_inherited`, `z_control`) are untyped, so the rule is what types them. `z_control` and `m_control` are typed with it.

## Third round, head bc363a221

The follower gives up all 118 forms of `forms_second.rb` but the control. `forms_third.rb` holds 45 new ones. Two ways to the object pass: `LocalJumpError#exit_value` of a proc that returns it, and `Rails.autoloaders.main.on_unload`. With a send by a computed name both are untyped. With a fold (`[one, :odd].inject(MSG.first)`), `MSG.first.to_proc.call(one, :odd)`, and `one.enum_for(*MSG)` both are written ::Integer and give :odd. The `class_of` forms show nothing, since nothing fills their list.
