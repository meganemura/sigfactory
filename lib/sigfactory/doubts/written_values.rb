# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "collection_flow"
require_relative "../ends/memo_ends"
require_relative "../next_values"
require_relative "../repeated_reads"
require_relative "../trees"

module Sigfactory
  # Pure: the app's Ruby texts and the calls the checker found in them in,
  # the defs that read the value of an attribute's write (`jar[:a] = value`,
  # `form.tags = value`) where that value is a collection out. Ruby gives
  # the collection itself after the writer ran, and the writer may have
  # filled it: a cookie jar puts a path and a time into the options it is
  # given. The checker takes the collection's type from the text, so Results
  # leaves those defs' results untyped. It knows Prism and nothing of Steep,
  # Rails, or files.
  #
  # It asks no writer what it does, since the one that runs may be another
  # than the text shows. A value that nothing reads is no matter here.
  module WrittenValues
    # The writes with a target among several values, whose value holds what
    # each target was given.
    TARGETS = [Prism::CallTargetNode, Prism::IndexTargetNode].freeze #: Array[singleton(Prism::Node)]

    # The literals that a writer can fill.
    LITERALS = [Prism::ArrayNode, Prism::HashNode].freeze #: Array[singleton(Prism::Node)]

    # The nodes that give the value of one of their parts.
    WAYS = [*MemoEnds::PASSING, Prism::StatementsNode, Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::WhenNode,
            Prism::AndNode, Prism::OrNode].freeze #: Array[singleton(Prism::Node)]

    # A text that may give the name Hash, or its writer, another body.
    OWN_HASH = /\bclass\s+(?:::)?Hash\b|\bHash\s*(?:\|\||&&)?=(?![=~>])|\bHash\.(?:class_eval|class_exec|prepend|include|define_method|send|public_send|alias_method)\b/ #: Regexp

    # @rbs texts: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    #: (Hash[String, String], Array[Parameters::Call]) -> Hash[[String, Integer], RepeatedReads::Found]
    def self.of(texts, calls)
      typed = calls.select { |call| call.name.match?(/[\w\]]=\z/) && call.arguments.last&.last.to_s.match?(CollectionFlow::COLLECTION) }
                   .to_set { [_1.path, _1.line, _1.name] }
      found = {} #: Hash[[String, Integer], RepeatedReads::Found]
      own = texts.each_value.any? { _1.match?(OWN_HASH) }
      texts.each do |path, text|
        next unless text.include?("=")

        places = [] #: Array[[Prism::Node, Array[Prism::DefNode]]]
        tree = Trees.parse(text).value
        nodes = [tree] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        plain = own ? [] : nodes.filter_map { default(_1) } #: Array[Prism::Node]
        adds = nodes.to_h { [added_to(_1), _1] }.compare_by_identity
        MemoEnds.read(tree, false, [], places) do |node|
          added_to(node) || (plain.none? { _1.equal?(node) } && fills?(node) { typed.include?([path, _1.location.start_line, _1.name.to_s]) })
        end
        # `(jar[:a] ||= []) << 1` gives its value to nothing else, so where
        # the text drops what `<<` gives, nothing reads the value.
        kept = places.to_set(&:first).compare_by_identity
        places.select! { |node,| fills?(node) { true } && (!adds.key?(node) || kept.include?(adds[node])) }
        places.each do |write, around|
          around.each do |definition|
            place = [path, definition.location.start_line] #: [String, Integer]
            lines = found[place]&.lines || Set.new #: Set[Integer]
            NextValues.carriers(definition, definition, lines) unless ends(definition.body).any? { _1.equal?(write) }
            why = "it reads the value of `#{write.slice.lines.first.to_s.strip}` at line #{write.location.start_line}, a collection that the writer may have filled"
            found[place] = RepeatedReads::Found.new(why: found[place]&.why || why, lines:)
          end
        end
      end
      found
    end

    # What stands in front of `<<`, out of its parentheses.
    #: (Prism::Node) -> Prism::Node?
    def self.added_to(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :<<

      unwrapped(node.receiver)
    end

    #: (Prism::Node?) -> Prism::Node?
    def self.unwrapped(node)
      return node unless node.is_a?(Prism::ParenthesesNode)

      inside = node.body
      unwrapped(inside.body.first) if inside.is_a?(Prism::StatementsNode) && inside.body.one?
    end

    # Whether the node writes a collection through a method. The block says
    # it of a call by the type the checker gave its value.
    # @rbs node: Prism::Node
    #: (Prism::Node) { (Prism::CallNode) -> boolish } -> boolish
    def self.fills?(node)
      case node
      when Prism::CallNode
        node.attribute_write? && (literal?(node.arguments&.arguments&.last) || yield(node))
      when Prism::MultiWriteNode
        [*node.lefts, *node.rights].any? { |target| TARGETS.any? { target.is_a?(_1) } }
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
        # These may give back what they wrote.
        literal?(node.value)
      end
    end

    # The write of `Hash.new { |hash, key| hash[key] = [] }`, where it is the
    # one statement of the block. Ruby hands the block the Hash it makes.
    #: (Prism::Node) -> Prism::Node?
    def self.default(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :new && %w[Hash ::Hash].include?(node.receiver&.slice)

      block = node.block
      return unless block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode) && body.body.one?

      taken = block.parameters
      hash = taken.parameters&.requireds&.first if taken.is_a?(Prism::BlockParametersNode)
      write = body.body.first
      return unless hash.is_a?(Prism::RequiredParameterNode) && write.is_a?(Prism::CallNode) && write.name == :[]=

      into = write.receiver
      write if into.is_a?(Prism::LocalVariableReadNode) && into.name == hash.name && into.depth.zero?
    end

    # Whether one of the ways through the value is such a literal.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.literal?(node)
      return LITERALS.any? { node.is_a?(_1) } if node.nil? || LITERALS.any? { node.is_a?(_1) }

      WAYS.any? { node.is_a?(_1) } && node.compact_child_nodes.any? { literal?(_1) }
    end

    # What a def's body ends with, on each way that the text shows as a
    # branch: a write there gives its value to the result and to nothing
    # else in the def.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.ends(node)
      case node
      when nil then []
      when Prism::StatementsNode then ends(node.body.last)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::ElseNode then ends(node.statements)
      when Prism::IfNode then ends(node.statements) + ends(node.subsequent)
      when Prism::UnlessNode then ends(node.statements) + ends(node.else_clause)
      else [node]
      end
    end
  end
end
