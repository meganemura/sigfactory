# frozen_string_literal: true

require_relative "prefix_inventory"
require_relative "../experiments/method_ast/dispatch_cache"
require "tmpdir"
require "fileutils"

lines = ["import SuperInventory", "open Lookup Sigfactory.SuperInventory"]
counts = Hash.new(0)
[false, true].product(%i[miss remove_method public private protected undef_method]).each do |continues, kind|
  parent = Class.new { def value = [2] }
  host = Class.new(parent)
  if continues
    host.class_eval { def value = [1, *super] }
  else
    host.class_eval { def value = [1] }
  end
  receiver = host.new
  cache = DispatchCache.new(receiver, :value)
  raise unless cache.check { true } == :checked
  old = PrefixInventory.capture(host, :value)
  prior = receiver.value
  layer = Module.new
  unless kind == :miss
    layer.define_method(:value) { [3] }
    layer.send(kind, :value)
  end
  host.include(layer)
  current = PrefixInventory.capture(host, :value)
  raise unless PrefixInventory.same_public_entry?(old, current)
  raise unless current.chain == [host, layer, *old.chain.drop(1)]
  listed, blocked = PrefixInventory.rows(old.chain.drop(1), current.chain.drop(1), :value).fetch(0)
  raise if blocked.nil?
  slot = blocked ? ".blocked" : listed ? ".body 3" : ".miss"
  fresh = begin
    receiver.value
  rescue NoMethodError => e
    raise unless e.name == :value
    nil
  end
  status = cache.check { true }
  expected = fresh.nil? ? :unresolved : continues ? :checked : :reused
  raise [kind, status].inspect unless status == expected
  counts[[status, prior == fresh]] += 1
  calls = continues ? "(fun n => n == 1)" : "(fun _ => false)"
  chain = "[.body 1, #{slot}, .body 2]"
  lines << "#guard SuperLookup.path #{calls} #{chain} == #{fresh ? "some #{fresh.inspect}" : 'none'}"
  lines << "#guard agree #{calls} [.body 1,.body 2] #{chain} == #{prior == fresh}"
end
# Equality of the visited definitions cannot cover ancestry observations.
parent = Class.new { def value = self.class.ancestors.size }
child = Class.new(parent) { def value = super }
receiver = child.new
first = PrefixInventory.capture(child, :value)
initial = receiver.value
child.include(Module.new)
last = PrefixInventory.capture(child, :value)
raise unless PrefixInventory.same_public_entry?(first, last)
raise unless first.body.super_method == last.body.super_method
raise unless receiver.value == initial + 1

Dir.mktmpdir do |dir|
  %w[Lookup PartialLookup Super].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  %w[PrefixInventory SuperInventory].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts counts.inspect
