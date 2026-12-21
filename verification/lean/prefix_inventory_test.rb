# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "prefix_inventory"

def layer(kind)
  mod = Module.new
  return mod if kind == :miss
  mod.define_method(:value) { :added }
  mod.send(kind, :value)
  mod
end

lines = ["import PrefixInventory", "open Sigfactory.PrefixInventory"]
counts = Hash.new(0)
kinds = %i[miss public protected private undef_method remove_method]
kinds.repeated_permutation(2) do |a,b|
  host = Class.new { def value = :original }
  before = PrefixInventory.chain(host)
  original = PrefixInventory.capture(host, :value)
  host.prepend(layer(a), layer(b))
  current = PrefixInventory.capture(host, :value)
  rows = PrefixInventory.rows(before, PrefixInventory.chain(host), :value)
  raise unless rows&.size == 2
  observed = begin
    host.new.public_send(:value)
  rescue NoMethodError
    :unavailable
  end
  raise unless PrefixInventory.same_public_entry?(original, current) == (observed == :original)
  counts[observed] += 1
  encoded = rows.map do |listed, blocked|
    raise "Ruby with undef reflection required" if blocked.nil?
    "⟨#{listed}, some #{blocked}⟩"
  end
  lines << "#guard ([#{encoded.join(',')}] : List Row).all absent == #{observed == :original}"
end
lines << "#guard !(absent ⟨false, none⟩)"
host = Class.new { def value = :original }
before = PrefixInventory.chain(host)
host.include(Module.new)
raise if PrefixInventory.rows(before, PrefixInventory.chain(host), :value)
# Same owner identities alone do not certify the old suffix.
before = PrefixInventory.chain(host)
original = PrefixInventory.capture(host, :value)
host.define_method(:value) { :changed }
current = PrefixInventory.capture(host, :value)
raise if PrefixInventory.same_public_entry?(original, current)
host.send(:private, :value)
raise unless current.body == host.instance_method(:value)
raise if PrefixInventory.same_public_entry?(current, PrefixInventory.capture(host, :value))
host.send(:public, :value)
raise unless PrefixInventory.rows(before, PrefixInventory.chain(host), :value) == [] &&
             host.new.value == :changed
Dir.mktmpdir do |dir|
  %w[Lookup PartialLookup].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  FileUtils.cp(File.join(__dir__, "PrefixInventory.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Ruby #{RUBY_VERSION} #{counts.inspect}"
