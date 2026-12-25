# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Pure: the app's Ruby texts and the writes of instance variables that
  # the checker reported in them in, the writes that it did not report out.
  # The checkers read some forms of Ruby as untyped and say nothing of a
  # write in one, as in a branch of `case ... in` or in `x&.count ||= (@a = 1)`,
  # so the other writes of the variable would give a type that this one
  # breaks. Which forms those are changes with a checker, so the rows are
  # compared with the text, and no form is named here. It knows Prism and
  # nothing of Steep, files, or Rails.
  class UnsaidWrites
    # The nodes that write an instance variable.
    WRITES = [Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
              Prism::InstanceVariableOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @writes: Hash[String, Array[[Integer, String, String?]]]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @writes = texts.transform_values { |text| text.include?("@") ? UnsaidWrites.in_text(text) : [] }.reject { |_, rows| rows.empty? }
    end

    # The first place of each write that no row speaks of, by the name of the
    # variable alone where the text does not show whose it is, and by the
    # class and the name elsewhere, as Workspace.set_writes takes them. A file
    # that the checker gave no answer for says nothing here.
    # @rbs assignments: Array[Results::Assignment]
    # @rbs unread: Array[String]
    #: (Array[Results::Assignment], Array[String]) -> [Hash[String, String], String?, Hash[[String, String?], String]]
    def sets(assignments, unread)
      # Two writes on one line, one of them unsaid, look alike but for their
      # number.
      said = assignments.map { [_1.path, _1.line, _1.name] }.tally
      names = {} #: Hash[String, String]
      own = {} #: Hash[[String, String?], String]
      @writes.except(*unread).each do |path, rows|
        written = rows.map { |line, name,| [path, line, name] }.tally
        rows.each do |line, name, owner|
          next if said.fetch([path, line, name], 0) >= written.fetch([path, line, name])

          owner ? own[[owner, name]] ||= "#{path}:#{line}" : names[name] ||= "#{path}:#{line}"
        end
      end
      [names, nil, own]
    end

    # Each write with its line and the class whose object it is on, nil where
    # the text does not say it: in a block, in a class method, and in a class
    # that is not opened by its plain name.
    # @rbs text: String
    #: (String) -> Array[[Integer, String, String?]]
    def self.in_text(text)
      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[[Integer, String, String?]]
      queue = [[result.value, [], nil]] #: Array[[Prism::Node, Array[String]?, String?]]
      queue.each do |node, nesting, owner|
        found << [node.location.start_line, (_ = node).name.to_s, owner] if WRITES.any? { node.is_a?(_1) }
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          nesting = nesting && path.is_a?(Prism::ConstantReadNode) ? [*nesting, path.name.to_s] : nil
          owner = nil
        when Prism::DefNode
          owner = nesting && !nesting.empty? && node.receiver.nil? ? "::#{nesting.join("::")}" : nil
          nesting = nil
        when Prism::BlockNode, Prism::LambdaNode, Prism::SingletonClassNode
          owner = nil
          nesting = nil
        end
        node.compact_child_nodes.each { |child| queue << [child, nesting, owner] }
      end
      found
    end
  end
end
