# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import MixinFootprint", "open Sigfactory.MixinFootprint Sigfactory.DispatchEffects"]
edges = %i[include prepend]
keys = %w[root leaf outside]
plans = edges.product(edges, [:before, :after], keys, [true, false])
plans.each do |edge, mix, timing, changed, callback|
  root, leaf, outside = keys.map { Module.new }
  root.public_send(edge, leaf)
  outside.include(root) # The reverse edge does not put outside in root.
  host = Class.new { def probe = :base }
  host.prepend(root) if timing == :after
  patch = Module.new { def probe = :extra }
  writes = [changed]
  if callback
    hook = mix == :include ? :included : :prepended
    patch.define_singleton_method(hook) do |_owner|
      leaf.define_method(:probe) { :extra }
      writes << "leaf"
    end
  end
  [root, leaf, outside].fetch(keys.index(changed)).public_send(mix, patch)
  host.prepend(root) if timing == :before
  unchanged = host.new.probe == :base
  raise "unexpected Ruby result" unless unchanged == (changed == "outside" && !callback)
  additions = writes.map { %Q(⟨"#{_1}",true,[]⟩) }.join(", ")
  lines << %Q(#guard separate ["root","leaf"] [#{additions}] == #{unchanged})
end
rows = '[⟨"root",false,["leaf"]⟩,⟨"leaf",false,[]⟩,⟨"outside",true,["root"]⟩]'
lines << %Q(#guard closed #{rows} ["root","leaf"])
lines << %Q(#guard !closed #{rows} ["root"])
lines << %Q(#guard !closed #{rows} ["root","leaf","outside"])
SelectorReplay.verify(lines)
puts "#{plans.size} Ruby comparisons and three closure checks passed"
