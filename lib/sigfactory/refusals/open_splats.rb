# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The refusals of a call that hands on a list or a hash of a size its text
  # does not show:
  #
  #     def path_of(order, *options) = title_path(order, *options)
  #     entries.map { |attributes| new(**attributes) }
  #
  # The checker refuses the first where `title_path` takes one argument, as if
  # the list held something, and the second where `new` requires a keyword, as
  # if the hash held none. Whether the call raises depends on what they hold,
  # which nothing says here.
  #
  # `def self.call(...) = new(...)` is one more: it hands on what its callers
  # give, and where no signature of the app says what that is, the checker sees
  # any number of arguments and refuses each method that takes a fixed one.
  #
  # Where the text shows it, the finding stays: a list written out, also in a
  # local with one write, and a hash whose keys leave out a required one. So
  # does each argument in front of the list that the method does not take.
  #
  # It is pure: a text, a diagnostic, and whether the app's signatures declare
  # a method in. It knows Prism and nothing of
  # Steep or files.
  class OpenSplats
    # A literal list can be mistaken for an array of tuples. Ask about
    # the same positional arguments without the splat, preserving offsets.
    # Only replace the sole argument of a parenthesized call on one line.
    # @rbs text: String
    #: (String) -> String?
    def self.explicit(text)
      return unless text.valid_encoding? && text.match?(/\*\s*\[/)

      copy = text.b
      changed = false
      tree = Trees.of(text)
      if tree.success?
        Trees.nodes(tree.value).each do |node|
          next unless node.is_a?(Prism::CallNode)

          args = node.arguments&.arguments
          next unless node.opening == "(" && args && args.one?

          splat = args.first
          next unless splat.is_a?(Prism::SplatNode)

          list = splat.expression
          next unless list.is_a?(Prism::ArrayNode) && list.opening == "[" && list.elements.any?
          next unless list.elements.all? { _1.is_a?(Prism::StringNode) || (_1.static_literal? && !_1.is_a?(Prism::HashNode)) }

          at = splat.location
          next unless node.location.start_line == node.location.end_line

          copy.setbyte(at.start_offset, 32)
          copy.setbyte(list.location.start_offset, 32)
          # The array and the call can each have a trailing comma.
          # Drop the inner one with the bracket, leaving byte offsets intact.
          tail = list.elements.fetch(-1).location.end_offset
          width = list.location.end_offset - tail
          copy[tail, width] = " " * width
          changed = true
        end
      end
      return unless changed

      copy.force_encoding(text.encoding)
      copy if Trees.of(copy).success?
    end

    REFUSED = %w[Ruby::UnexpectedPositionalArgument Ruby::InsufficientKeywordArguments].freeze #: Array[String]
    FORWARDED = "Ruby::IncompatibleArgumentForwarding" #: String
    REQUIRED = /\AMore keyword arguments are required: (.+)\z/ #: Regexp

    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::Node]
    # @rbs @signed: ^(String, Symbol, String) -> bool

    # signed says whether a signature of the app declares the method of a
    # class, by its kind and name.
    # @rbs signed: ^(String, Symbol, String) -> bool
    # @rbs &text: (String) -> String?
    #: (^(String, Symbol, String) -> bool) { (String) -> String? } -> void
    def initialize(signed, &text)
      @signed = signed
      @text = text
      @trees = {}
    end

    # Whether the refusal stands only on what such a list or hash holds.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def unknown?(diagnostic)
      return false unless REFUSED.include?(diagnostic.id) || diagnostic.id == FORWARDED

      program = @trees[diagnostic.path] ||= Trees.parse(@text.call(diagnostic.path) || "").value
      return forwarded?(program, diagnostic, []) if diagnostic.id == FORWARDED
      return keywords?(program, diagnostic) unless diagnostic.id == "Ruby::UnexpectedPositionalArgument"

      list = nil #: Prism::SplatNode?
      each(program) { |node| list ||= node if node.is_a?(Prism::SplatNode) && at?(node.location, diagnostic) }
      held = list&.expression
      !list.nil? && !shown(held, program).is_a?(Prism::ArrayNode)
    end

    private

    # Whether the place is in a def that takes `...` and that no signature of
    # the app declares.
    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    # @rbs nesting: Array[String]
    #: (Prism::Node, Diagnostic, Array[String]) -> bool
    def forwarded?(node, diagnostic, nesting)
      return false unless diagnostic.line.between?(node.location.start_line, node.location.end_line)

      case node
      when Prism::ClassNode, Prism::ModuleNode then nesting = [*nesting, node.constant_path.slice.delete_prefix("::")]
      when Prism::SingletonClassNode then nesting = [*nesting, "<<"]
      when Prism::DefNode
        if node.parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)
          kind = node.receiver || nesting.last == "<<" ? :singleton : :instance
          return !@signed.call((nesting - ["<<"]).join("::"), kind, node.name.to_s)
        end
      end
      node.compact_child_nodes.any? { forwarded?(_1, diagnostic, nesting) }
    end

    # Whether a hash that the call takes apart may hold each keyword that the
    # call does not spell.
    # @rbs program: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> bool
    def keywords?(program, diagnostic)
      required = REQUIRED.match(diagnostic.message)&.[](1).to_s.split(", ")
      calls = [] #: Array[Prism::CallNode]
      each(program) { |node| calls << node if node.is_a?(Prism::CallNode) && (at?(node.location, diagnostic) || at?(node.message_loc, diagnostic)) }
      hashes = calls.flat_map do |call|
        last = call.arguments&.arguments&.last
        last.is_a?(Prism::KeywordHashNode) ? last.elements.grep(Prism::AssocSplatNode) : [] #: Array[Prism::AssocSplatNode]
      end
      return false if hashes.empty? || required.empty?

      values = hashes.map { shown(_1.value, program) }
      return true unless values.all?(Prism::HashNode)

      (required - values.flat_map { keys(_1) }).empty?
    end

    # @rbs hash: Prism::Node?
    #: (Prism::Node?) -> Array[String]
    def keys(hash)
      return [] unless hash.is_a?(Prism::HashNode)

      hash.elements.filter_map { |pair| pair.key.unescaped if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) }
    end

    # The value itself, or what the one write of the local gives it. A list or
    # a hash that takes another one apart shows nothing.
    # @rbs value: Prism::Node?
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node) -> Prism::Node?
    def shown(value, program)
      if value.is_a?(Prism::LocalVariableReadNode)
        around = program
        each(program) { |node| around = node if node.is_a?(Prism::DefNode) && within?(value, node) }
        writes = [] #: Array[Prism::Node]
        each(around) { |node| writes << node if named?(node, value.name) }
        only = writes.first
        value = writes.one? && only.is_a?(Prism::LocalVariableWriteNode) ? only.value : nil
      end
      case value
      when Prism::ArrayNode then value unless value.elements.empty? || value.elements.any?(Prism::SplatNode)
      when Prism::HashNode then value if value.elements.none?(Prism::AssocSplatNode)
      end
    end

    # Whether the node may give the local a value or change the one it has.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def named?(node, name)
      case node
      when Prism::CallNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        held = node.receiver
        held.is_a?(Prism::LocalVariableReadNode) && held.name == name
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
           Prism::KeywordRestParameterNode
        node.name == name
      else false
      end
    end

    # @rbs inner: Prism::Node
    # @rbs outer: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def within?(inner, outer) = outer.location.start_offset <= inner.location.start_offset && inner.location.end_offset <= outer.location.end_offset

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic)
      !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
