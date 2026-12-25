# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Whether a `method_missing` answers none of the names it is asked about, and
  # hands each to the method behind it, as a gem writes one that answers names
  # of one form alone:
  #
  #     def method_missing(name, *args, &block)
  #       if name.to_s.match(/^is_(\w+)[?]$/)
  #         return has_role?($1, args.first)
  #       end if Roles.shortcuts
  #       super
  #     end
  #
  # It follows the body for each name: a test of the name against a literal has
  # an answer, a plain question of a constant or of self may have either, and
  # what runs must end in a bare `super`. It lists the forms it reads, and a
  # body with any other form on the way hands nothing on.
  #
  # Knows Prism and nothing of Rails, files, or Steep: a text, the line a def
  # starts on, and the names in, a yes or no out.
  module PassesOn
    # The end of the body and the way past a statement.
    HANDED = :handed #: Symbol
    PAST = :past #: Symbol
    # A test that either answer may follow.
    EITHER = :either #: Symbol

    # @rbs text: String
    # @rbs line: Integer
    # @rbs names: Array[String]
    #: (String, Integer, Array[String]) -> bool
    def self.all?(text, line, names)
      result = Trees.parse(text)
      return false unless result.success?

      defs = Trees.nodes(result.value).select { |node| node.is_a?(Prism::DefNode) && node.name == :method_missing && node.location.start_line == line } #: Array[Prism::DefNode]
      return false unless defs.size == 1 && (node = defs.fetch(0)).receiver.nil?

      parameters = node.parameters or return false
      asked = parameters.requireds.first
      # A default is code that runs ahead of the body.
      return false unless asked.is_a?(Prism::RequiredParameterNode) && parameters.optionals.empty? && parameters.keywords.empty?

      names.all? { |name| through(node.body, Asked.new(parameter: asked.name, name:), last: true) == HANDED }
    end

    # The name that Ruby asks for, and the parameter that holds it.
    Asked = Data.define(
      :parameter, #: Symbol
      :name #: String
    )

    # HANDED where the code ends the method with what `super` gives, PAST where
    # it goes on, nil where it may do another thing. last says that the value
    # of the code is the method's.
    # @rbs node: Prism::Node?
    # @rbs asked: Asked
    # @rbs last: bool
    #: (Prism::Node?, Asked, last: bool) -> Symbol?
    def self.through(node, asked, last:)
      case node
      when nil then PAST
      when Prism::StatementsNode
        node.body.each_with_index do |each, index|
          way = through(each, asked, last: last && index == node.body.size - 1)
          return way unless way == PAST
        end
        PAST
      when Prism::ForwardingSuperNode then HANDED if last && node.block.nil?
      when Prism::ReturnNode
        given = node.arguments&.arguments || []
        HANDED if given.size == 1 && given.first.is_a?(Prism::ForwardingSuperNode) && through(given.first, asked, last: true)
      when Prism::ElseNode then through(node.statements, asked, last:)
      when Prism::IfNode then branch(node.predicate, node.statements, node.subsequent, asked, last:)
      when Prism::UnlessNode then branch(node.predicate, node.else_clause, node.statements, asked, last:)
      end
    end
    private_class_method :through

    # @rbs test: Prism::Node
    # @rbs yes: Prism::Node?
    # @rbs no: Prism::Node?
    # @rbs asked: Asked
    # @rbs last: bool
    #: (Prism::Node, Prism::Node?, Prism::Node?, Asked, last: bool) -> Symbol?
    def self.branch(test, yes, no, asked, last:)
      case answer(test, asked)
      when true then through(yes, asked, last:)
      when false then through(no, asked, last:)
      when EITHER
        ways = [through(yes, asked, last:), through(no, asked, last:)]
        # A way that ended in `super` is done, so the other says what follows.
        (ways.include?(PAST) ? PAST : HANDED) if ways.all?
      end
    end
    private_class_method :branch

    # What the test gives for the name, nil where it is not read.
    # @rbs node: Prism::Node
    # @rbs asked: Asked
    #: (Prism::Node, Asked) -> (bool | Symbol)?
    def self.answer(node, asked)
      case node
      when Prism::ParenthesesNode
        body = node.body
        answer(body.body.fetch(0), asked) if body.is_a?(Prism::StatementsNode) && body.body.size == 1
      when Prism::AndNode, Prism::OrNode
        # The value that ends it, with no look at the right side.
        ends = node.is_a?(Prism::OrNode)
        left = answer(node.left, asked)
        return left if left.nil? || left == ends

        right = answer(node.right, asked)
        return right if left != EITHER || right.nil? || right == ends

        EITHER
      when Prism::CallNode
        return negated(node, asked) if node.name == :!

        named = test(node, asked)
        named.nil? && plain?(node) ? EITHER : named
      end
    end
    private_class_method :answer

    #: (Prism::CallNode, Asked) -> (bool | Symbol)?
    def self.negated(node, asked)
      inner = node.receiver && node.arguments.nil? ? answer(node.receiver, asked) : nil
      [true, false].include?(inner) ? !inner : inner
    end
    private_class_method :negated

    # A test of the name itself against literals.
    #: (Prism::CallNode, Asked) -> bool?
    def self.test(node, asked)
      given = node.arguments&.arguments || []
      receiver = node.receiver
      return nil if receiver.nil? || node.block || given.empty?

      if %i[match match? =~ ===].include?(node.name)
        return nil unless given.size == 1

        pattern, value = pattern(receiver) ? [receiver, given.first] : [given.first, receiver]
        return nil if node.name == :=== && pattern != receiver

        found = pattern(pattern)
        return found && subject(value, asked) ? found.match?(asked.name) : nil
      end

      kind = subject(receiver, asked) or return nil
      texts = given.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : nil }
      case node.name
      when :start_with? then asked.name.start_with?(*texts.compact) if texts.all?
      when :end_with? then asked.name.end_with?(*texts.compact) if texts.all?
      when :==
        other = given.first
        # A Symbol equals no String.
        if other.is_a?(Prism::SymbolNode) then kind == Symbol && other.unescaped == asked.name
        elsif other.is_a?(Prism::StringNode) then kind == String && other.unescaped == asked.name
        end
      end
    end
    private_class_method :test

    # The pattern that a node writes out, with nothing put into it.
    #: (Prism::Node?) -> Regexp?
    def self.pattern(node)
      return nil unless node.is_a?(Prism::RegularExpressionNode)

      Regexp.new(node.unescaped, node.options & (Regexp::IGNORECASE | Regexp::EXTENDED | Regexp::MULTILINE))
    rescue RegexpError
      nil
    end
    private_class_method :pattern

    # The class of a value that is the name: Ruby hands the method a Symbol.
    #: (Prism::Node?, Asked) -> (singleton(Symbol) | singleton(String))?
    def self.subject(node, asked)
      return Symbol if node.is_a?(Prism::LocalVariableReadNode) && node.name == asked.parameter
      return nil unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && subject(node.receiver, asked)

      { to_s: String, name: String, to_sym: Symbol }[node.name]
    end
    private_class_method :subject

    # A question with no argument of a constant or of self, whose code holds no
    # local of the method.
    #: (Prism::CallNode) -> bool
    def self.plain?(node)
      return false if node.block || node.arguments

      on = node.receiver
      on.nil? || on.is_a?(Prism::SelfNode) || on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)
    end
    private_class_method :plain?
  end
end
