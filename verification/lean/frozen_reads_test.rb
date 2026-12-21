# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "active_support/json"
require "active_support/version"

# Only array slots, using core methods, with process-local identity.
# Deliberately reject everything outside this fixture grammar.
def snapshot(root)
  nodes = [root]
  ids = {}.compare_by_identity
  ids[root] = 0
  rows = []
  until rows.size == nodes.size
    node = nodes.fetch(rows.size)
    raise TypeError unless Object.instance_method(:instance_of?).bind_call(node, Array)
    edges = []
    Array.instance_method(:each).bind_call(node) do |child|
      unless ids.key?(child)
        ids[child] = nodes.size
        nodes << child
      end
      edges << ids.fetch(child)
    end
    rows << [Object.instance_method(:frozen?).bind_call(node), edges]
  end
  rows
end

leaf = []
root = [leaf, leaf].freeze
shallow = snapshot(root)
leaf << root
raise if shallow == snapshot(root)
leaf.freeze
closed = snapshot(root)
begin
  leaf.clear
  raise "mutation succeeded"
rescue FrozenError
  raise unless closed == snapshot(root)
end
liar = []
def liar.frozen? = true
raise unless liar.frozen? && !snapshot(liar).first.first
begin
  snapshot(["unsupported"].freeze)
  raise "unexpected grammar"
rescue TypeError
end

lines = ["import FrozenReads", "open Sigfactory.FrozenReads"]
[[shallow, false], [closed, true], [snapshot(liar), false]].each_with_index do |(rows, expected), n|
  cells = rows.map { |flag, edges| "⟨#{flag}, #{edges.inspect}⟩" }
  lines << "def h#{n} : Heap := fun i => ([#{cells.join(', ')}] : List Cell)[i]?.getD ⟨false, []⟩"
  lines << "#guard sealedGraph h#{n} #{rows.each_index.to_a.inspect} 0 == #{expected}"
end
lines << "#guard sealedGraph h1 [0] 0 == false"
Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "FrozenReads.lean"), dir)
  file = File.join(dir, "Check.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end

encoding = ActiveSupport::JSON::Encoding
flags = %i[@encoder_without_options @encoder_without_escape].map do |name|
  object = encoding.instance_variable_get(name) or raise "cache missing"
  Object.instance_method(:frozen?).bind_call(object)
end
puts "Active Support #{ActiveSupport::VERSION::STRING} cached root freeze flags #{flags.inspect}"
