# frozen_string_literal: true

require_relative "constructor_dispatch"
require "tmpdir"
require "fileutils"

# No execution of target text. Intern field IDs per candidate.
class ConstructorWrites
  def initialize
    @lines = ["import ConstructorDispatch", "open Sigfactory.ConstructorDispatch"]
  end

  def reason(child, parent, init, tracked)
    first, call, *tail = init.body.body if init.body.is_a?(Prism::StatementsNode)
    return :parent_shape unless tail&.empty? && first.is_a?(Prism::InstanceVariableWriteNode) &&
      first.value.is_a?(Prism::LocalVariableReadNode) && call.is_a?(Prism::CallNode) &&
      !call.receiver && !call.arguments && !call.block
    return :override if ConstructorDispatch.index(child).key?(call.name)
    helpers = ConstructorDispatch.index(parent)[call.name]
    return :unresolved unless helpers&.one?
    helper = helpers.first
    return :helper_shape unless !helper.parameters && helper.body.is_a?(Prism::StatementsNode)
    writes = helper.body.body
    return :helper_shape unless writes.all? { |w| w.is_a?(Prism::InstanceVariableWriteNode) && w.value.is_a?(Prism::NilNode) }
    methods = ConstructorDispatch.index(child)[:initialize]
    return :child_shape unless methods&.one? && tracked.one?
    assignment = methods.first.body.body.grep(Prism::InstanceVariableWriteNode).first
    return :rhs unless assignment.value.is_a?(Prism::StringNode)
    return :arguments unless methods.first.body.body.any? { |n| n.is_a?(Prism::ForwardingSuperNode) && !n.block }
    ids = ([tracked.first,first.name] + writes.map(&:name)).uniq
    fields = [first, *writes].map { |w| ids.index(w.name) }
    return :overlap if fields.include?(0)
    rest = fields.drop(1).map { |i| "(#{i},0)" }.join(",")
    @lines << "example (h : Heap) (v arg : Nat) : " \
      "([(#{fields.first},arg),#{rest}] : List Write).foldl put (put h (0,v)) = " \
      "put (([(#{fields.first},arg),#{rest}] : List Write).foldl put h) (0,v) := " \
      "commute (0,v) [(#{fields.first},arg),#{rest}] h (by simp [disjoint])"
    :disjoint_writes
  end

  def verify
    Dir.mktmpdir do |dir|
      %w[Lookup PartialLookup].each do |name|
        FileUtils.cp(File.expand_path("../experiments/method_ast/#{name}.lean", __dir__), dir)
      end
      FileUtils.cp(File.expand_path("../lean/ConstructorDispatch.lean", __dir__), dir)
      file = File.join(dir, "Replay.lean")
      File.write(file, @lines.join("\n"))
      raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  reader = ConstructorWrites.new
  ConstructorParent.run(ARGV, dispatch: reader)
  reader.verify
end
