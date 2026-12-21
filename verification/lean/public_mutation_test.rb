# frozen_string_literal: true

require "tmpdir"
require "fileutils"

lines = ["import PublicForward", "open Sigfactory.PublicForward"]
modes = {public: ".pub", private: ".priv", protected: ".prot"}
counts = Hash.new(0)
modes.keys.repeated_permutation(3) do |initial, declared, current|
  parent = Class.new do
    def probe(x) = [:invoke, x]
    send(initial, :probe)
  end
  child = Class.new(parent) do
    send(declared, :probe)
    private def method_missing(name, x)
      raise unless name == :probe
      [:missing, x]
    end
  end
  obj = child.new
  token = Object.new
  before = obj.public_send(:probe, token).first
  args = modes.values_at(initial, declared, initial).join(" ")
  old = before == :invoke ? ".invoke 7" : ".missing (some 8)"
  lines << "example : route (inherited #{args} 7) [.body 8] = #{old} := rfl"
  parent.send(current, :probe)
  tag, value = obj.public_send(:probe, token)
  raise unless value.equal?(token)
  counts[[before, tag]] += 1
  expected = tag == :invoke ? ".invoke 7" : ".missing (some 8)"
  args = modes.values_at(initial, declared, current).join(" ")
  lines << "example : route (inherited #{args} 7) [.body 8] = #{expected} := rfl"
  child.class_eval do
    private def method_missing(name, x)
      raise unless name == :probe
      [:replacement, x]
    end
  end
  result, same = obj.public_send(:probe, token)
  raise unless same.equal?(token) && %i[invoke replacement].include?(result)
  updated = result == :invoke ? ".invoke 7" : ".missing (some 9)"
  lines << "example : route (inherited #{args} 7) [.body 9] = #{updated} := rfl"
end
Dir.mktmpdir do |dir|
  %w[Lookup PartialLookup].each do |name|
    FileUtils.cp(File.expand_path("../experiments/method_ast/#{name}.lean", __dir__), dir)
  end
  FileUtils.cp(File.join(__dir__, "PublicForward.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
p counts
