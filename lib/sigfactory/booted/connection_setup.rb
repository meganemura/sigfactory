# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Whether the text of an app's configure_connection shows that it gives
  # no column of SQLite another type. An app often has one, to set a pragma
  # or to add a function to SQL. Running it proves nothing: it may do one
  # thing on the database it is tried on and another on the app's.
  #
  # So the body may hold only what is listed here, in every branch of it:
  # super, a PRAGMA, and the calls that set up SQLite's own connection, with
  # literals, constants, and values of the configuration. A block handed to
  # SQLite runs later and may compute what it likes, as long as nothing in
  # it can reach the adapter it was written in.
  #
  # Knows Prism and nothing of Rails or files: a text and the line of the
  # def in, a reason or nil out.
  module ConnectionSetup
    # The methods of SQLite3::Database that set it up and run no SQL.
    CONNECTION = %i[
      busy_handler busy_handler_timeout= busy_timeout busy_timeout= collation create_aggregate create_aggregate_handler
      create_function define_aggregator define_function define_function_with_flags extended_result_codes=
    ].freeze #: Array[Symbol]

    # The calls that run one statement of SQL, on the adapter or on
    # SQLite's connection. Only a PRAGMA is read: a temporary table, for
    # one, would stand in front of the app's.
    SQL = %i[execute raw_execute].freeze #: Array[Symbol]

    # The methods of Active Record's adapter class that read a value of the
    # configuration.
    CASTS = %i[type_cast_config_to_integer type_cast_config_to_boolean].freeze #: Array[Symbol]

    # What a value of the configuration, a literal, or a local is asked.
    VALUES = %i[[] fetch dig key? to_i to_f to_s to_sym nil? present? blank? presence zero? positive? ! == != < > <= >= + - * /].freeze #: Array[Symbol]

    # The calls with no receiver that a block may make: Ruby's own, and what
    # the block of create_aggregate says to SQLite's builder. The caller
    # makes sure that the adapter answers none of them in its own way.
    BLOCK = %i[sleep raise step finalize].freeze #: Array[Symbol]

    # The names from which a block could find the adapter again.
    ROOTS = %i[ActiveRecord ActiveSupport ObjectSpace].freeze #: Array[Symbol]

    # The nodes of a block that name the object the block was written in, or
    # change its class. Ruby has no other way to it but a call with no
    # receiver, which is read apart.
    INSIDE = [
      Prism::SelfNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode, Prism::DefNode, Prism::ClassNode,
      Prism::ModuleNode, Prism::SingletonClassNode, Prism::AliasMethodNode, Prism::UndefNode, Prism::XStringNode,
      Prism::InterpolatedXStringNode, Prism::BlockArgumentNode, Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
      Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode,
      Prism::InstanceVariableTargetNode, Prism::ClassVariableReadNode, Prism::ClassVariableWriteNode,
      Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode, Prism::ClassVariableOperatorWriteNode,
      Prism::ClassVariableTargetNode, Prism::GlobalVariableReadNode, Prism::GlobalVariableWriteNode,
      Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode, Prism::GlobalVariableOperatorWriteNode,
      Prism::GlobalVariableTargetNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
      Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode,
      Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathTargetNode
    ].freeze #: Array[untyped]

    # Why the def on the line is not shown to leave the types alone, nil
    # where it is.
    #: (String, Integer, Symbol) -> String?
    def self.reason(text, line, name)
      parsed = Trees.parse(text)
      return "its file does not parse" unless parsed.success?

      defs = [] #: Array[Prism::DefNode]
      each(parsed.value) { |node| defs << node if node.is_a?(Prism::DefNode) && node.location.start_line == line && node.name == name }
      method = defs.first
      return "no def of it stands there" unless method && defs.one?

      body = method.body
      return "it calls super nowhere" unless body.is_a?(Prism::StatementsNode)
      opening = body.body.first
      return "it does not call super first" unless opening.is_a?(Prism::ForwardingSuperNode) && opening.block.nil? && !method.parameters

      refused = body.body.drop(1).filter_map { |node| refused(node) }.first
      "line #{refused.location.start_line} holds #{refused.slice.lines.first.to_s.strip}" if refused
    end

    # The first node of a statement, or of a value in one, that is not on
    # the list, nil where all of it is.
    #: (Prism::node?) -> Prism::node?
    def self.refused(node)
      case node
      when nil, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::StringNode,
           Prism::SymbolNode, Prism::LocalVariableReadNode
        nil
      when Prism::InstanceVariableReadNode
        node unless node.name == :@config
      when Prism::StatementsNode, Prism::ParenthesesNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::AndNode,
           Prism::OrNode, Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::LocalVariableWriteNode
        first(node.compact_child_nodes)
      when Prism::CallNode then call(node)
      else node
      end
    end

    #: (Array[Prism::node]) -> Prism::node?
    def self.first(nodes) = nodes.filter_map { |node| refused(node) }.first

    #: (Prism::CallNode) -> Prism::node?
    def self.call(node)
      receiver = node.receiver
      arguments = node.arguments&.arguments || []
      block = node.block
      if SQL.include?(node.name) && (receiver.nil? || connection?(receiver))
        return node if block || !pragma?(arguments.first)

        return first(arguments)
      end
      return node if receiver.nil?

      if connection?(receiver)
        return node unless CONNECTION.include?(node.name)
        return block if block && !block.is_a?(Prism::BlockNode)

        return arguments.filter_map { |argument| refused_argument(argument) }.first || (reaching(block) if block)
      end
      return node if block
      return first(arguments) if CASTS.include?(node.name) && adapter_class?(receiver)
      return node unless VALUES.include?(node.name)

      environment?(receiver) ? first(arguments) : first([receiver, *arguments])
    end

    # SQLite's connection may be given a constant, such as a set of flags
    # or a class that computes an aggregate. Nothing calls a method of the
    # constant here.
    #: (Prism::node) -> Prism::node?
    def self.refused_argument(node)
      node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? nil : refused(node)
    end

    # The first node in a block that could reach the adapter.
    #: (Prism::node) -> Prism::node?
    def self.reaching(block)
      found = nil #: Prism::node?
      each(block) do |node|
        found ||= node if INSIDE.any? { |kind| node.is_a?(kind) } ||
                          (node.is_a?(Prism::CallNode) && node.receiver.nil? && !BLOCK.include?(node.name)) ||
                          (node.is_a?(Prism::ConstantReadNode) && ROOTS.include?(node.name)) ||
                          (node.is_a?(Prism::ConstantPathNode) && ROOTS.include?(node.name))
      end
      found
    end

    # SQLite's own connection, as Active Record holds it.
    #: (Prism::node) -> bool
    def self.connection?(node)
      case node
      when Prism::InstanceVariableReadNode then node.name == :@raw_connection
      when Prism::CallNode then node.name == :raw_connection && node.receiver.nil? && node.arguments.nil? && node.block.nil?
      else false
      end
    end

    # self.class, as Active Record's own set-up writes it.
    #: (Prism::node) -> bool
    def self.adapter_class?(node)
      node.is_a?(Prism::CallNode) && node.name == :class && node.receiver.is_a?(Prism::SelfNode)
    end

    #: (Prism::node) -> bool
    def self.environment?(node) = node.is_a?(Prism::ConstantReadNode) && node.name == :ENV

    # Whether the text is one PRAGMA, as far as it is written out. A value
    # put into it cannot start another statement: SQLite runs the first.
    #: (Prism::node?) -> bool
    def self.pragma?(node)
      start = node.is_a?(Prism::InterpolatedStringNode) ? node.parts.first : node
      start.is_a?(Prism::StringNode) && start.unescaped.match?(/\A\s*PRAGMA\s/i)
    end

    #: (Prism::node) { (Prism::node) -> void } -> void
    def self.each(node, &block)
      yield node
      node.compact_child_nodes.each { |child| each(child, &block) }
    end
  end
end
