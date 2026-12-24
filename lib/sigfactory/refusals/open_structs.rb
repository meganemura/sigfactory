# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # Finds the refusals of the keywords of `OpenStruct.new(id: 1)`. Where the
  # signatures of another library name the class and do not say what `new`
  # takes, the checker reads the one of Object, which takes nothing. Ruby's
  # own takes any names with their values.
  #
  # Only keywords written out as names count, and only of Ruby's own class: a
  # text of the app that opens OpenStruct, gives the constant another value,
  # or may define a `new` or an `initialize` there keeps the refusal.
  #
  # It finds the refusals of what an OpenStruct holds too, as `label.name`
  # and `label.color = "dark"`, which no signature says. Ruby gives nil for a
  # name it does not hold, which hides a misspelled one. So a name counts
  # where some text of the app gives it to an OpenStruct or writes it, and
  # every name does where one of them is made from what no text spells, as
  # `OpenStruct.new(row)` is. `label.name(2)` raises and stays refused.
  #
  # It is pure: a diagnostic, the text of its file, and the texts of the app
  # in. It knows Prism and nothing of Steep or files.
  class OpenStructs
    NAME = "OpenStruct" #: String
    REFUSED = "Ruby::UnexpectedKeywordArgument" #: String
    MISSING = /\AType `::OpenStruct` does not have method/ #: Regexp

    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @text: ^(String) -> String?
    # @rbs @own: bool?
    # @rbs @names: Set[String?]?

    # texts gives every text of the app, and is asked for only where a
    # diagnostic needs it.
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &text: (String) -> String?
    #: (^() -> Hash[String, String]) { (String) -> String? } -> void
    def initialize(texts, &text)
      @texts = texts
      @text = text
      @own = nil
      @names = nil
    end

    # Whether the diagnostic refuses a keyword that OpenStruct.new takes.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def taken?(diagnostic)
      return false unless diagnostic.id == REFUSED

      text = @text.call(diagnostic.path) || ""
      text.include?(NAME) && given?(Trees.parse(text).value, [diagnostic.line, diagnostic.column]) && !own?
    end

    # Whether the diagnostic refuses to read or write what an OpenStruct
    # holds.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(diagnostic)
      return false unless diagnostic.id == "Ruby::NoMethod" && diagnostic.message.match?(MISSING)

      held?(Trees.parse(@text.call(diagnostic.path) || "").value, [diagnostic.line, diagnostic.column]) && !own?
    end

    private

    # Whether the name at the place is called with nothing, or written to.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, [Integer, Integer]) -> bool
    def held?(node, at)
      if node.is_a?(Prism::CallNode) && (name = node.message_loc) && name.start_line == at.first
        # The checker puts a refused write on its `=`.
        return true if node.attribute_write? && (value = node.arguments&.location) && at.last.between?(name.start_character_column, value.start_character_column - 1)
        return node.arguments.nil? && !node.block.is_a?(Prism::BlockArgumentNode) && names.intersect?([nil, node.name.to_s.delete_suffix("?")]) if name.start_character_column == at.last
      end
      node.compact_child_nodes.any? { held?(_1, at) }
    end

    # The names that the texts of the app give to an OpenStruct, or write on
    # any value, and nil in them where one takes what its text does not spell.
    #: () -> Set[String?]
    def names
      @names ||= begin
        found = Set.new #: Set[String?]
        waiting = @texts.call.values.select { _1.include?(NAME) || _1.include?(" = ") }.map { Trees.parse(_1).value } #: Array[Prism::Node]
        while (node = waiting.shift)
          waiting.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode)

          found << node.name.to_s.delete_suffix("=") if node.attribute_write?
          found.merge(given(node)) if node.name == :new && named?(node.receiver)
        end
        found
      end
    end

    # The names an `OpenStruct.new` is given, and nil for what is not spelled.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String?]
    def given(call)
      (call.arguments&.arguments || []).flat_map do |value|
        # Ruby raises for a number.
        next [] if value.is_a?(Prism::IntegerNode)
        next [nil] unless value.is_a?(Prism::KeywordHashNode) || value.is_a?(Prism::HashNode)

        value.elements.map { |pair| pair.is_a?(Prism::AssocNode) && ((key = pair.key).is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) ? key.unescaped : nil }
      end
    end

    # Whether the place is one of the keywords of an `OpenStruct.new` that
    # is given nothing but keywords, each with its name written out.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, [Integer, Integer]) -> bool
    def given?(node, at)
      if node.is_a?(Prism::CallNode) && node.name == :new && named?(node.receiver)
        only, *more = node.arguments&.arguments || []
        if only.is_a?(Prism::KeywordHashNode) && more.empty? && only.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
          return true if only.elements.any? { [_1.location.start_line, _1.location.start_character_column] == at }
        end
      end
      node.compact_child_nodes.any? { given?(_1, at) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def named?(node) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.slice.delete_prefix("::") == NAME

    # Whether the app has an OpenStruct of its own, or may give Ruby's
    # another `new`. A definition of either name on a class that its text
    # names is that class's, which is this one only where a text opens it.
    #: () -> bool
    def own?
      known = @own
      return known unless known.nil?

      texts = @texts.call
      definitions = Redefined.definitions(texts)
      @own = texts.any? { |_, text| text.include?(NAME) && writes?(Trees.parse(text).value) } || definitions.any? do |one|
        next !one.label.start_with?("prepend", "load of a computed path") if one.names.nil?

        (one.owners.nil? || one.owners.any? { _1.split("::").last == NAME }) && %w[new initialize].any? { |name| ClosedWorld.gives?(one, name) }
      end
    end

    # Whether the tree uses the constant in any way but to call it: it opens
    # the class, assigns the name, or hands the class on. A call on it that
    # defines something is one of the definitions.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def writes?(node)
      case node
      when Prism::CallNode
        return [node.arguments, node.block].compact.any? { writes?(_1) } if named?(node.receiver)
      when Prism::ConstantReadNode, Prism::ConstantWriteNode, Prism::ConstantPathNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
           Prism::ConstantOperatorWriteNode, Prism::SymbolNode, Prism::StringNode
        name = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped.scrub : node.name.to_s
        return true if name.include?(NAME)
      end
      node.compact_child_nodes.any? { writes?(_1) }
    end
  end
end
