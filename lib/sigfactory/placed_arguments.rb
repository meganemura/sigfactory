# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # The arguments of a call with a splat whose place no splat can change:
  # `size` in `pack(size, *rest)`, and `label:` in `pack(**options, label: name)`,
  # which Ruby takes over a `label:` that the options hold.
  #
  # It is pure: a text in, and for each line and method name what every call
  # of the name on that line keeps in its place, out.
  module PlacedArguments
    # How many plain arguments stand in front of the first splat, the
    # keywords that stand behind the last keyword splat, and whether a splat
    # adds plain arguments.
    Placed = Data.define(
      :count, #: Integer
      :keywords, #: Array[String]
      :moving #: bool
    )

    # @rbs text: String
    #: (String) -> Hash[[Integer, String], Placed]
    def self.of(text)
      found = {} #: Hash[[Integer, String], Array[Placed]]
      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        (found[[node.location.start_line, node.name.to_s]] ||= []) << read(node) if node.is_a?(Prism::CallNode)
        pending.concat(node.compact_child_nodes)
      end
      found.transform_values do |rows|
        rows.reduce { |one, other| Placed.new(count: [one.count, other.count].min.to_i, keywords: one.keywords & other.keywords, moving: one.moving || other.moving) } || rows.fetch(0)
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Placed
    def self.read(node)
      list = node.arguments&.arguments || [] #: Array[Prism::Node]
      plain = list.grep_v(Prism::KeywordHashNode)
      ahead = plain.take_while { !_1.is_a?(Prism::SplatNode) && !_1.is_a?(Prism::ForwardingArgumentsNode) }
      # What `...` hands on may hold any keyword.
      forwards = plain.any?(Prism::ForwardingArgumentsNode)
      last = list.last
      pairs = last.is_a?(Prism::KeywordHashNode) && !forwards ? last.elements : [] #: Array[Prism::Node]
      # An empty hash literal cannot replace an earlier keyword.
      pairs = pairs.reject do |pair|
        pair.is_a?(Prism::AssocSplatNode) && (value = pair.value).is_a?(Prism::HashNode) && value.elements.empty?
      end
      # A key that is no plain symbol may be any name, as a splat's may.
      behind = pairs.reverse.map { |pair| pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) ? key.unescaped : nil }.take_while { !_1.nil? }
      Placed.new(count: ahead.size, keywords: behind.compact.reverse, moving: ahead.size < plain.size)
    end
    private_class_method :read
  end
end
