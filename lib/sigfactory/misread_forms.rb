# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "next_values"
require_relative "parameters"

module Sigfactory
  # Pure: a Ruby text and the calls the checker found in it in, the defs that hold a form which the checkers read
  # as something else than Ruby does out, with the lines of the calls and
  # instance variable writes in each. Results leaves such a def untyped, and
  # Workspace leaves untyped a value written to an instance variable or
  # passed to a method on one of those lines. It knows Prism and nothing of
  # Steep, files, or Rails.
  #
  # The forms are rare, so the whole def counts, whatever the value goes to:
  #
  # - `pairs.map { |key, value = 2| value }`. Ruby spreads one Array over the
  #   parameters, and the checkers give the first the Array and the second
  #   its default.
  # - `pairs.map { |pair, by: 1| pair }`. Ruby spreads nothing over one
  #   parameter beside keywords, and the checkers do.
  # - `pairs.map(&->(pair) { pair })`. A lambda takes the Array as it is, and
  #   Steep spreads it.
  # - `Hash[pairs]`. The checkers take the overload for a list of keys and
  #   values, which makes the Array both a key and a value. `Hash` may stand
  #   in a local or have a subclass, so the checker's calls say which calls
  #   are such.
  module MisreadForms
    # A text that may hold one.
    MAY = /\|[^|]*[=:*][^|]*\||&[\s(]*(?:->|(?:Kernel\.)?lambda\b)/ #: Regexp

    # The calls whose block Ruby reads as it reads a def or a lambda: it
    # spreads no Array.
    STRICT = %i[lambda define_method define_singleton_method].freeze #: Array[Symbol]

    # @rbs text: String
    #: (String) -> NextValues::Found
    def self.scan(text)
      return NextValues::NONE unless text.scrub.match?(MAY)

      found(text) { misread(_1) }
    end

    # The same for `Hash[pairs]`, by the calls the checker found in the text.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> NextValues::Found
    def self.hashes(text, calls)
      on = calls.select { |call| call.reached.include?("::Hash.[]") }.to_set(&:line)
      return NextValues::NONE if on.empty?

      found(text) { |node| "it calls `Hash[]` with one value" if node.is_a?(Prism::CallNode) && node.name == :[] && on.include?(node.location.start_line) && one_value?(node) }
    end

    # The defs and lines of the nodes that the block gives a reason for.
    # @rbs text: String
    # @rbs &reason: (Prism::Node) -> String?
    #: (String) { (Prism::Node) -> String? } -> NextValues::Found
    def self.found(text, &reason)
      result = Prism.parse(text)
      return NextValues::NONE unless result.success?

      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      queue = [[result.value, result.value]] #: Array[[Prism::Node, Prism::Node]]
      while (pair = queue.shift)
        node, scope = pair
        node.compact_child_nodes.each { |child| queue << [child, NextValues::SCOPES.any? { child.is_a?(_1) } ? child : scope] }
        why = reason.call(node) or next
        defs[scope.location.start_line] ||= "#{why} on line #{node.location.start_line}, which the checker reads in another way than Ruby" if scope.is_a?(Prism::DefNode)
        NextValues.carriers(scope, scope, lines)
      end
      NextValues::Found.new(defs: defs, lines: lines)
    end

    # What a call holds of the forms, for the reason.
    # @rbs call: Prism::Node
    #: (Prism::Node) -> String?
    def self.misread(call)
      return unless call.is_a?(Prism::CallNode) || call.is_a?(Prism::SuperNode) || call.is_a?(Prism::ForwardingSuperNode)

      block = call.block
      case block
      when Prism::BlockNode
        return if call.is_a?(Prism::CallNode) && STRICT.include?(call.name)

        list = listed(block.parameters) or return
        count = [list.requireds, list.optionals, list.posts].sum(&:size) + (list.rest ? 1 : 0)
        return "it holds a block with a default beside another parameter" if list.optionals.any? && count > 1

        "it holds a block with one parameter beside keywords" if count == 1 && list.rest.nil? && (list.keywords.any? || list.keyword_rest)
      when Prism::BlockArgumentNode
        "it passes a lambda as a block" if takes_values?(block.expression)
      end
    end

    # Whether a call passes one value that is no literal Hash. `Hash[*list]`
    # may pass one too.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.one_value?(call)
      arguments = call.arguments&.arguments || []
      only = arguments.first
      arguments.size == 1 && !(only.is_a?(Prism::HashNode) || only.is_a?(Prism::KeywordHashNode))
    end

    # Whether an expression is a lambda written there with a parameter.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.takes_values?(node)
      case node
      when Prism::ParenthesesNode, Prism::StatementsNode then node.compact_child_nodes.any? { takes_values?(_1) }
      when Prism::LambdaNode then !node.parameters.nil?
      when Prism::CallNode
        made = node.block
        node.name == :lambda && made.is_a?(Prism::BlockNode) && !made.parameters.nil?
      else false
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::ParametersNode?
    def self.listed(node) = node.is_a?(Prism::BlockParametersNode) ? node.parameters : nil

    private_class_method :found, :misread, :one_value?, :takes_values?, :listed
  end
end
