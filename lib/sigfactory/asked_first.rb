# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "conditions"
require_relative "diagnosis"
require_relative "trees"

module Sigfactory
  # The refusals of a call that the code makes only where the value itself
  # said that it answers:
  #
  #     order.print_label if order.respond_to?(:print_label)
  #
  # The checker follows no `respond_to?`, and refuses the call where the
  # type of the value does not name it, which is why the code asks.
  #
  # The refusal goes only where the text shows that the test holds at the
  # call: on the right of `&&`, in the branch of an `if`, or after a
  # `return unless`; with the same name, spelled as a symbol or a string; and
  # on the same value: self with no block in between, a constant, or a local
  # that is written once. A test of another name keeps it, and so does any
  # app that writes a `respond_to?` of its own.
  #
  # A constant that no signature declares and that the code reads only where
  # `defined?` found it, as `Tracker.call if defined?(Tracker)`, goes the same
  # way: such a library is there in one environment and not in another. The
  # test has to name that constant, or one inside it.
  #
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class AskedFirst
    REFUSED = "Ruby::NoMethod" #: String
    UNKNOWN = "Ruby::UnknownConstant" #: String

    # A method that a value said it answers: the value as written, nil for
    # self, and the name.
    Answered = Data.define(
      :value, #: Prism::Node?
      :name, #: Symbol
      :hidden #: bool
    )

    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::Node]

    # How often the code gives the local a value, a parameter of the name
    # included.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Integer
    def self.writes(node, name)
      own =
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode then node.name == name ? 1 : 0
        else 0
        end
      own + node.compact_child_nodes.sum { writes(_1, name) }
    end

    # Whether a def of the text may answer `respond_to?` in place of Ruby's.
    # @rbs text: String
    #: (String) -> bool
    def self.replaced?(text) = text.match?(/\bdef\s+(?:self\.)?respond_to\?/)

    # @rbs &text: (String) -> String?
    #: () { (String) -> String? } -> void
    def initialize(&text)
      @text = text
      @trees = {}
    end

    # Whether the call is reached only where the value said it answers it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(diagnostic)
      return false unless diagnostic.id == REFUSED

      text = @text.call(diagnostic.path) || ""
      return false unless text.include?("respond_to?")

      path = path_to(@trees[diagnostic.path] ||= Trees.parse(text).value, diagnostic) or return false
      call = path.last
      return false unless call.is_a?(Prism::CallNode)

      around = path.rindex { _1.is_a?(Prism::DefNode) } || 0
      path = path.drop(around)
      known(path).any? { |answered| answered.name == call.name && same?(answered, call, path.first) }
    end

    # Whether the constant is read only where `defined?` found it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def found?(diagnostic)
      return false unless diagnostic.id == UNKNOWN

      text = @text.call(diagnostic.path) || ""
      return false unless text.include?("defined?")

      name = diagnostic.message[/`(?:.*::)?(\w+)`\z/, 1] or return false
      path = constant_to(@trees[diagnostic.path] ||= Trees.parse(text).value, diagnostic, name) or return false
      read = path.last or return false
      Conditions.holding(path).any? { |held| held.truth && (test = held.test).is_a?(Prism::DefinedNode) && inside?(test.value, read.slice) }
    end

    private

    # Whether finding the one constant finds the other.
    # @rbs found: Prism::Node
    # @rbs read: String
    #: (Prism::Node, String) -> bool
    def inside?(found, read)
      return false unless found.is_a?(Prism::ConstantReadNode) || found.is_a?(Prism::ConstantPathNode)

      asked = found.slice
      asked = asked.delete_prefix("::") unless read.start_with?("::")
      asked == read || asked.start_with?("#{read}::")
    end

    # The nodes around the constant that the diagnostic is of, with it last.
    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    # @rbs name: String
    #: (Prism::Node, Diagnostic, String) -> Array[Prism::Node]?
    def constant_to(node, diagnostic, name)
      return unless diagnostic.line.between?(node.location.start_line, node.location.end_line)
      return [node] if node.is_a?(Prism::ConstantReadNode) && node.name.to_s == name && at?(node.location, diagnostic)
      return [node] if node.is_a?(Prism::ConstantPathNode) && node.name.to_s == name && at?(node.name_loc, diagnostic)

      node.compact_child_nodes.each do |child|
        path = constant_to(child, diagnostic, name)
        return [node, *path] if path
      end
      nil
    end

    # The nodes around the refused call, the outermost first, with the call
    # last.
    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]?
    def path_to(node, diagnostic)
      return unless diagnostic.line.between?(node.location.start_line, node.location.end_line)

      node.compact_child_nodes.each do |child|
        path = path_to(child, diagnostic)
        return [node, *path] if path
      end
      [node] if node.is_a?(Prism::CallNode) && refused?(node, diagnostic)
    end

    # @rbs call: Prism::CallNode
    # @rbs diagnostic: Diagnostic
    #: (Prism::CallNode, Diagnostic) -> bool
    def refused?(call, diagnostic)
      return true if at?(call.message_loc, diagnostic)

      at?(call.location, diagnostic) && diagnostic.message.end_with?("does not have method `#{call.name}`")
    end

    # What each test that holds at the end of the path says. In a block that
    # does not hold the test, self may be another object.
    # @rbs path: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Answered]
    def known(path)
      Conditions.holding(path).flat_map do |held|
        test = held.test
        next [] unless held.truth && test.is_a?(Prism::CallNode)

        held.outside ? asked(test).reject { _1.value.nil? } : asked(test)
      end
    end

    # @rbs test: Prism::CallNode
    #: (Prism::CallNode) -> Array[Answered]
    def asked(test)
      name, hidden, more = test.arguments&.arguments
      return [] unless test.name == :respond_to? && more.nil? && test.block.nil?
      return [] unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

      value = test.receiver
      [Answered.new(value: value.is_a?(Prism::SelfNode) ? nil : value, name: name.unescaped.to_sym, hidden: !hidden.nil? && !hidden.is_a?(Prism::FalseNode))]
    end

    # Whether the call is on the value that was asked. A private method
    # answers a call with no receiver alone.
    # @rbs answered: Answered
    # @rbs call: Prism::CallNode
    # @rbs around: Prism::Node?
    #: (Answered, Prism::CallNode, Prism::Node?) -> bool
    def same?(answered, call, around)
      value = answered.value
      receiver = call.receiver
      return false if answered.hidden && !receiver.nil?
      return receiver.nil? || receiver.is_a?(Prism::SelfNode) if value.nil?

      case value
      when Prism::ConstantReadNode, Prism::ConstantPathNode then receiver.class == value.class && receiver&.slice == value.slice
      when Prism::LocalVariableReadNode
        receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == value.name && !around.nil? && AskedFirst.writes(around, value.name) <= 1
      else false
      end
    end

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic) = !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
  end
end
