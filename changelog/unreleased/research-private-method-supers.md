- With types from bodies on, a private method's parameters and those of an `initialize` stay untyped where something the checker does not read may call it:
  a `super` that no class's own hierarchy shows (a prepended module, `Class.new(Cart) { ... }`, a singleton method), a computed `send` in Object, in a superclass or an included module, or in a block, a string run as code, and Ruby itself, which calls names such as `coerce`, `call`, or `marshal_load` on an object it is handed.
  Before, such a call could pass a value the written type did not hold.
