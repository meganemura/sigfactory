# frozen_string_literal: true

require_relative "constant_snapshot"
require_relative "../lean/selector_replay"

lines = ["import ConstantSnapshot", "open Sigfactory.ConstantSnapshot Sigfactory.MixinAlias"]
["", "module M; end"].each_with_index do |inner, i|
  source = "module M; end; module Outer; #{inner}; module Inner; Saved = M; end; end"
  dst, path, src, obj = ConstantSnapshot.extract(source).fetch(0)
  root = Module.new
  root.module_eval(source)
  outer = root.const_get(:Outer, false)
  saved = outer.const_get(:Inner, false).const_get(:Saved, false)
  owner = i.zero? ? root : outer
  raise unless saved.equal?(owner.const_get(:M, false))
  owner.send(:remove_const, :M)
  owner.const_set(:M, Module.new)
  raise if saved.equal?(owner.const_get(:M, false))
  raise unless saved.equal?(outer.const_get(:Inner, false).const_get(:Saved, false))
  raise unless dst == "Outer::Inner::Saved" && src == (i.zero? ? "M" : "Outer::M")

  defined = i.zero? ? ["M"] : ["M", "Outer::M"]
  lines << "def env#{i} : Env := fun k => if #{defined.inspect}.contains k then some k else none"
  lines << "#guard lookup env#{i} #{path.inspect} == some (#{src.inspect}, #{obj.inspect})"
  lines << "#guard deps env#{i} #{path.inspect} == #{path.take(3 - i).inspect}"
  lines << "#guard !clear [#{obj.inspect}] env#{i} [.copy #{dst.inspect} #{src.inspect}, " \
           ".bind #{src.inspect} (some \"replacement\"), .write #{dst.inspect}]"
end
["module A::B; end", "M = Missing", "M = ::X", "autoload :M, 'm'", "M = X if flag"].each do |source|
  raise if ConstantSnapshot.extract(source)
end
SelectorReplay.verify(lines)
puts "Two Ruby lookups, five refusals and six Lean controls passed"
