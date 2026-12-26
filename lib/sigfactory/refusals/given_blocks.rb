# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # Finds the refusals of a nil on the block of a method that each of its
  # callers gives one:
  #
  #     def self.each_open(orders, &block)
  #       orders.each { |order| block.call(order) if order.open? }
  #     end
  #
  # The signature of the method says that a caller may leave the block out, so
  # the checker takes `block` for a Proc or nil. Here the callers are asked:
  # each call of the name in the texts of the app gives a block, written there
  # or handed on from a method that is asked the same. A text that spells the
  # name as a symbol or a string may call it with none, and so may code that
  # nobody shows, so a method with no caller keeps its refusal.
  #
  # Only what a Proc answers counts, so `block.clal(order)` stays refused.
  #
  # It is pure: a diagnostic, the text of its file, and the texts of the app
  # in. It knows Prism and nothing of Steep or files.
  class GivenBlocks
    REFUSED = /\AType `\(\^.*\| nil\)` does not have method `([^`]+)`/m #: Regexp

    # The nodes that give a local its name or a value.
    NAMES = [
      Prism::BlockLocalVariableNode, Prism::BlockParameterNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
      Prism::LocalVariableTargetNode, Prism::LocalVariableWriteNode, Prism::OptionalKeywordParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
      Prism::RequiredParameterNode, Prism::RestParameterNode
    ].freeze #: Array[Class]

    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @text: ^(String) -> String?
    # @rbs @given: Hash[Symbol, bool]

    # texts gives every text of the app, and is asked for only where a
    # diagnostic needs it.
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &text: (String) -> String?
    #: (^() -> Hash[String, String]) { (String) -> String? } -> void
    def initialize(texts, &text)
      @texts = texts
      @text = text
      @given = {}
    end

    # Whether the diagnostic refuses a call on a block that is always given.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def given?(diagnostic)
      asked = REFUSED.match(diagnostic.message)&.[](1)
      return false unless diagnostic.id == "Ruby::NoMethod" && asked && Proc.public_method_defined?(asked)

      line, column = diagnostic.line, diagnostic.column
      found = false
      each_node(Trees.parse(@text.call(diagnostic.path) || "").value) do |node, method|
        read = node.receiver if node.is_a?(Prism::CallNode)
        name = node.message_loc if node.is_a?(Prism::CallNode)
        next unless method && name && read.is_a?(Prism::LocalVariableReadNode) && name.start_line == line && name.start_character_column == column

        found = own?(method, read.name) && always?(method.name)
      end
      found
    end

    private

    # Each node with the def that it stands in.
    # @rbs node: Prism::Node
    # @rbs method: Prism::DefNode?
    # @rbs &block: (Prism::Node, Prism::DefNode?) -> void
    #: (Prism::Node, ?Prism::DefNode?) { (Prism::Node, Prism::DefNode?) -> void } -> void
    def each_node(node, method = nil, &block)
      yield node, method
      case node
      when Prism::DefNode then method = node
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then method = nil
      end
      node.compact_child_nodes.each { each_node(_1, method, &block) }
    end

    # Whether the name is the block of the def, and of nothing else in it.
    # @rbs method: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> bool
    def own?(method, name)
      return false unless method.parameters&.block&.name == name

      others = 0
      each_node(method) { |node, _| others += 1 if NAMES.include?(node.class) && (_ = node).name == name }
      others == 1
    end

    # Whether each call of the name gives a block. A name that is asked while
    # it is being answered hands on what its other callers give.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def always?(name)
      @given.fetch(name) do
        @given[name] = true
        spelled = /(?<![\w@$])#{Regexp.escape(name.to_s)}(?![\w?!])/
        calls = 0
        given = @texts.call.all? do |path, text|
          next true unless text.match?(spelled)
          # A template is no Ruby that is read here.
          next false if path.match?(/\.(?:erb|haml|slim)\z/)

          bare = 0
          each_node(Trees.parse(text).value) do |node, method|
            bare += 1 unless gives?(name, node, method)
            calls += 1 if node.is_a?(Prism::CallNode) && node.name == name && method&.name != name
          end
          bare.zero?
        end
        @given[name] = given && calls.positive?
      end
    end

    # Whether the node leaves the method of the name with a block: no call of
    # it without one, and no way to call it that the text does not show.
    # @rbs name: Symbol
    # @rbs node: Prism::Node
    # @rbs method: Prism::DefNode? -- the def around it
    #: (Symbol, Prism::Node, Prism::DefNode?) -> bool
    def gives?(name, node, method)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped != name.to_s
      when Prism::CallNode
        return true unless node.name == name

        block = node.block
        block.is_a?(Prism::BlockArgumentNode) ? handed?(block.expression, method) : !block.nil?
      else true
      end
    end

    # Whether `&value` surely gives a block.
    # @rbs value: Prism::Node?
    # @rbs method: Prism::DefNode?
    #: (Prism::Node?, Prism::DefNode?) -> bool
    def handed?(value, method)
      case value
      when Prism::SymbolNode, Prism::LambdaNode then true
      when Prism::CallNode then value.name == :method && value.receiver.nil?
      when Prism::LocalVariableReadNode then !method.nil? && own?(method, value.name) && always?(method.name)
      else false
      end
    end
  end
end
