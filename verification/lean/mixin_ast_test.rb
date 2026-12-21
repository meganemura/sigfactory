# frozen_string_literal: true

require_relative "mixin_ast"
require_relative "selector_replay"

lines = ["import MixinAst", "open Sigfactory.MixinAst",
         'def env : Sigfactory.MixinAlias.Env := fun n => if n == "Current" then some "original" else none']
plans = %w[Current Saved].product(%w[probe other], [true, false], [true, false], %i[include prepend])
plans.each do |slot, name, save_first, restore, edge|
  scope = Module.new
  original = scope.const_set(:Current, Module.new)
  root = Module.new
  root.public_send(edge, original)
  host = Class.new { def probe = :base }
  host.prepend(root)
  source = []
  source << "Saved = Current" if save_first
  source.concat(["remove_const(:Current)", "Current = Module.new"])
  source << "Saved = Current" unless save_first
  source << "#{slot}.define_method(:#{name}) { :changed }"
  source.concat(["remove_const(:Current)", "Current = Saved"]) if restore
  text = source.join("\n")
  program = MixinAst.extract(text) or raise text
  # Only execute this fixed fixture, never input to the source reader.
  scope.module_eval(text)
  same = host.new.probe == :base
  lines << %Q(#guard accepts "probe" ["original"] env #{program} == #{same})
end

["Module = Current", "Saved = Module", "remove_const(:Module)", "remove_const(:bad)",
 "Module.define_method(:new) { :changed }", "", "Saved = unknown", "Saved = Current if flag", "Current = Module.new { callback }",
 "X::Saved = Current", "Current.define_method(name) { :changed }",
 "Current.define_method(:probe) { work }", "Current = Module.new; callback",
 "remove_const(:Current); if"].each { raise _1 if MixinAst.extract(_1) }
["Saved = Missing", "remove_const(:Unknown)", "Missing.define_method(:other) { :changed }"].each do |text|
  program = MixinAst.extract(text) or raise text
  lines << %Q(#guard !accepts "probe" ["original"] env #{program})
end
SelectorReplay.verify(lines)
puts "#{plans.size} histories, 14 unsupported forms and three unknown bindings passed"
