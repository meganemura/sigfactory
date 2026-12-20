# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: a Ruby text in, the defs whose body ends with a memo of an
  # instance variable (`@x ||= value`) out, each with the variable and the
  # line of the write. It knows Prism and nothing of Steep or files.
  #
  # The checker types such a body from the write alone and leaves the old
  # value out, so Results gives it the type decided for the variable
  # instead (SIGFACTORY_IVAR_MEMO=1). Only a body that is a list of
  # statements counts: a def with rescue or ensure can end with another
  # value, which the checker types on its own.
  module MemoEnds
    # @rbs line: Integer -- the line of the def
    # @rbs write: Integer -- the line of the `||=`
    # @rbs name: String -- the variable, as `@x`
    Found = Data.define(:line, :write, :name)

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      found = [] #: Array[Found]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        memo = last_of(node.body) or next
        found << Found.new(line: node.location.start_line, write: memo.location.start_line, name: memo.name.to_s)
      end
      found
    end

    # The `@x ||= value` a body ends with, through parentheses that hold
    # one statement, or nil.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::InstanceVariableOrWriteNode?
    def self.last_of(node)
      last = node.is_a?(Prism::StatementsNode) ? node.body.last : node
      return last if last.is_a?(Prism::InstanceVariableOrWriteNode)
      return nil unless last.is_a?(Prism::ParenthesesNode)

      inner = last.body
      inner.is_a?(Prism::StatementsNode) && inner.body.size == 1 ? last_of(inner) : nil
    end
  end
end
