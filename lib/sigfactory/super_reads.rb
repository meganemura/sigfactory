# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, how each def that reads `super` with no argument
  # reads it out. A model's def that replaces a reader Rails generates gets
  # the type of that reader for its super, and two things about the def's
  # result do not show in the type. It knows Prism and nothing of Steep,
  # Rails, or files.
  module SuperReads
    # The calls that give the same class of value each time for the same
    # receiver, and change nothing.
    KEEPS = %i[html_safe to_s to_sym strip squish presence downcase upcase].freeze #: Array[Symbol]

    # guarded: some `super&.name`, for which the checker adds a nil also
    # where super never gives one. steady: the def is super alone, or calls
    # of KEEPS on it, so a second read gives what the first one gave.
    Found = Data.define(
      :line, #: Integer
      :method, #: String
      :guarded, #: bool
      :steady #: bool
    )

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("super")

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      found = [] #: Array[Found]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) && node.body

        inside = [node.body] #: Array[Prism::Node?]
        inside.each { |each| inside.concat(each.compact_child_nodes) if each }
        guarded = inside.any? { |each| each.is_a?(Prism::CallNode) && each.safe_navigation? && above?(each.receiver) }
        next unless inside.any? { above?(_1) }

        found << Found.new(line: node.location.start_line, method: node.name.to_s, guarded: guarded, steady: steady?(node))
      end
      found
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.above?(node)
      return node.block.nil? if node.is_a?(Prism::ForwardingSuperNode)

      node.is_a?(Prism::SuperNode) && node.arguments.nil? && node.block.nil?
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.steady?(node)
      body = node.body
      node.parameters.nil? && body.is_a?(Prism::StatementsNode) && body.body.one? && handed_on?(body.body.first)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.handed_on?(node)
      above?(node) || (node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && KEEPS.include?(node.name) && handed_on?(node.receiver))
    end
  end
end
