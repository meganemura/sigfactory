# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../redefined"
require_relative "../trees"
require_relative "given_names"
require_relative "ruby_calls"

module Sigfactory
  # What every caller of a def writes for one of its parameters, where the
  # texts show each caller. It is pure: the texts and a read of the parameter
  # in, the arguments out, or nil. A def counts by its name alone, on any
  # receiver, so a call that reaches another def of the name only adds one.
  #
  # The files that no one parsed are the caller's to ask. It knows Prism and
  # nothing of Rails or files.
  module WrittenArguments
    # What may run an earlier line of a def once more.
    AGAIN = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::RetryNode, Prism::RedoNode].freeze #: Array[Class]

    # The arguments; nil where a text may call the def by its name, spells the
    # name in a string, passes on what it got with super, or hides the argument
    # behind a splat, where no text calls it, and where Ruby or a sign of its
    # own (`row[1] = 2`, `row.size += 1`) may. A block has a
    # Binding, which could write the local before a read behind it: with
    # blocks, the caller asks for a time before any such write.
    # @rbs root: Prism::Node
    # @rbs read: Prism::LocalVariableReadNode
    # @rbs texts: Hash[String, String]
    # @rbs settled: Hash[String, Set[Integer]] -- by path, the offsets of the calls by a name that is known to be another
    # @rbs blocks: bool
    #: (Prism::Node, Prism::LocalVariableReadNode, Hash[String, String], Hash[String, Set[Integer]], ?blocks: bool) -> Array[Prism::Node]?
    def self.of(root, read, texts, settled, blocks: false)
      at = read.location.start_offset
      method = Trees.nodes(root).filter_map { _1 if _1.is_a?(Prism::DefNode) && _1.location.start_offset < at && at < _1.location.end_offset }.max_by { _1.location.start_offset } or return
      place = method.parameters&.requireds&.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == read.name }
      return if place.nil? || GivenNames.bindings(method, read.name) != 1 || !method.name.match?(/\A[[:alpha:]_]\w*[?!]?\z/) || method.name == :initialize || RubyCalls.may_call?(method.name)
      return if !blocks && (GivenNames.rebinds?(method, blocks: true) || Trees.nodes(method).any? { |node| AGAIN.any? { node.is_a?(_1) } || ((node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && node.location.start_offset < at) })

      least, = Redefined.arity(method)
      word = method.name.to_s
      found = [] #: Array[Prism::Node]
      texts.each do |path, text|
        known = settled.fetch(path) { Set.new }
        nodes = Trees.nodes(Trees.of(text).value)
        nodes.each do |node|
          case node
          when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode then return if node.unescaped.b.include?(word)
          when Prism::DefNode then return if node.name == method.name && Trees.nodes(node).any? { _1.is_a?(Prism::SuperNode) || _1.is_a?(Prism::ForwardingSuperNode) }
          when Prism::CallNode
            given = node.arguments&.arguments || []
            if node.name == method.name
              argument = given[place]
              return if argument.nil? || given.take(place + 1).any? { hides?(_1) }

              found << argument
            elsif BY_NAME.include?(node.name) && !given.empty? && !named?(given.fetch(0)) && !known.include?(node.location.start_offset)
              return if ClosedWorld::METHOD_OBJECTS.include?(node.name) || given.any? { hides?(_1) } || given.size > least
            end
          end
        end
      end
      found unless found.empty?
    end

    BY_NAME = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).to_set.freeze #: Set[Symbol]

    #: (Prism::Node) -> bool
    def self.hides?(node) = node.is_a?(Prism::SplatNode) || node.is_a?(Prism::ForwardingArgumentsNode)
    private_class_method :hides?

    #: (Prism::Node) -> bool
    def self.named?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    private_class_method :named?
  end
end
