# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"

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
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class AskedFirst
    REFUSED = "Ruby::NoMethod" #: String

    # The nodes whose body may run on another object.
    BLOCKS = [Prism::BlockNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # A method that a value said it answers: the value as written, nil for
    # self, and the name.
    Answered = Data.define(
      :value, #: Prism::Node?
      :name, #: Symbol
      :hidden #: bool
    )

    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::Node]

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

      path = path_to(@trees[diagnostic.path] ||= Prism.parse(text).value, diagnostic) or return false
      call = path.last
      return false unless call.is_a?(Prism::CallNode)

      around = path.rindex { _1.is_a?(Prism::DefNode) } || 0
      path = path.drop(around)
      known(path).any? { |answered| answered.name == call.name && same?(answered, call, path.first) }
    end

    private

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

    # What each test that holds at the end of the path says.
    # @rbs path: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Answered]
    def known(path)
      found = [] #: Array[Answered]
      path.each_cons(2) do |node, inner|
        next if node.nil? || inner.nil?

        found.reject! { _1.value.nil? } if BLOCKS.any? { _1 === node }
        case node
        when Prism::AndNode then found.concat(said(node.left, true)) if inner.equal?(node.right)
        when Prism::OrNode then found.concat(said(node.left, false)) if inner.equal?(node.right)
        when Prism::IfNode then found.concat(said(node.predicate, inner.equal?(node.statements))) unless inner.equal?(node.predicate)
        when Prism::UnlessNode then found.concat(said(node.predicate, !inner.equal?(node.statements))) unless inner.equal?(node.predicate)
        when Prism::StatementsNode
          node.body.take_while { !_1.equal?(inner) }.each { found.concat(after(_1)) }
        end
      end
      found
    end

    # What holds after a statement that leaves the code otherwise.
    # @rbs statement: Prism::Node
    #: (Prism::Node) -> Array[Answered]
    def after(statement)
      case statement
      when Prism::IfNode then return said(statement.predicate, false) if statement.subsequent.nil? && leaves?(statement.statements)
      when Prism::UnlessNode then return said(statement.predicate, true) if statement.else_clause.nil? && leaves?(statement.statements)
      when Prism::OrNode then return said(statement.left, true) if leaves?(statement.right)
      when Prism::AndNode then return said(statement.left, false) if leaves?(statement.right)
      end
      []
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def leaves?(node)
      node = node.body.last if node.is_a?(Prism::StatementsNode)
      case node
      when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode then true
      when Prism::CallNode then node.receiver.nil? && node.name == :raise
      else false
      end
    end

    # What the condition says where it is true, or where it is false.
    # @rbs condition: Prism::Node
    # @rbs holds: bool
    #: (Prism::Node, bool) -> Array[Answered]
    def said(condition, holds)
      case condition
      when Prism::ParenthesesNode
        body = condition.body
        only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.size == 1
        only ? said(only, holds) : []
      when Prism::AndNode then holds ? said(condition.left, true) + said(condition.right, true) : []
      when Prism::OrNode then holds ? [] : said(condition.left, false) + said(condition.right, false)
      when Prism::CallNode
        receiver = condition.receiver
        return receiver ? said(receiver, !holds) : [] if condition.name == :!

        holds ? asked(condition) : []
      else []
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
        receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == value.name && !around.nil? && writes(around, value.name) <= 1
      else false
      end
    end

    # How often the code gives the local a value, a parameter of the name
    # included.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Integer
    def writes(node, name)
      own =
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode then node.name == name ? 1 : 0
        else 0
        end
      own + node.compact_child_nodes.sum { writes(_1, name) }
    end

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic) = !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
  end
end
