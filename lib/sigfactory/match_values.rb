# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"

module Sigfactory
  # The refusals of a nil on what a match gave, where the code runs only
  # behind the match:
  #
  #     return unless line =~ /\A(\w+): /
  #     name, rest = $1, $'
  #     name.upcase
  #
  # The checker knows `$1` and `$'` as a String or nil wherever they stand.
  # Behind a match that held, the text in front of it, the matched one, and
  # the one behind it are strings, and so is a group that every match goes
  # through. A group that a match may leave out, as `(b)?` or one side of a
  # `|`, keeps the finding.
  #
  # A later match in the same method gives the variables new values, and many
  # methods match, so no call may run between the match and the read of the
  # variable. A local that is written once, from such a variable, holds what
  # the variable gave.
  #
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class MatchValues
    # The variables of a match that hold no group.
    WHOLE = %i[$` $& $'].freeze #: Array[Symbol]

    LEAVES = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[Class]

    # What may not stand in a pattern whose groups are counted here: names and
    # conditions change how groups count, and a comment may hold a bracket.
    UNREAD = /\(\?(?:<[a-z_]|'|\(|#)|\\[gkKQE]|\(\?[a-z]*x/i #: Regexp

    # @rbs @text: ^(String) -> String?
    # @rbs @matches: ^() -> bool
    # @rbs @trees: Hash[String, Prism::ProgramNode]

    # What stands in a source for the value of an `#{}`.
    FILLED = "\0" #: String

    # Whether a match of the pattern gives the group a value each time. The
    # source is read without the x flag. What fills an `#{}` in front of the
    # group may hold a group itself, and one behind the group's start does not
    # move its number.
    # @rbs source: String
    # @rbs number: Integer
    #: (String, Integer) -> bool
    def self.always?(source, number)
      return false if UNREAD.match?(source)

      filled = source.index(FILLED) || source.size
      # Each open bracket: the number of its group, or nil, whether it asks for
      # what is not there, and whether a `|` stands in it. The first is the
      # pattern itself.
      open = [[0, false, false]] #: Array[[Integer?, bool, bool]]
      inside = nil #: Array[[Integer?, bool, bool]]?
      count = 0
      at = 0
      while at < source.size
        case source[at]
        when "\\" then at += 1
        when "["
          close = class_end(source, at) or return false
          at = close
        when "("
          plain = source[at + 1] != "?"
          count += 1 if plain
          open.push([(count if plain), source[at + 1, 2] == "?!" || source[at + 1, 3] == "?<!", false])
          if plain && count == number
            return false if at > filled

            inside = open.map(&:dup)
          end
        when "|"
          number_of, negative, = open.fetch(-1)
          open[-1] = [number_of, negative, true]
        when ")"
          closed = open.pop or return false
          return false if open.empty?

          # The bracket is one the group is in, or the group.
          if inside && inside.size > open.size
            return false if closed[1] || source[at + 1, 1].to_s.match?(/[?*{]/) || (closed[2] && closed[0] != number)

            inside.pop
          end
        end
        at += 1
      end
      !inside.nil? && open.one? && !open.fetch(0)[2]
    end

    # Where the `[` at the place ends.
    # @rbs source: String
    # @rbs at: Integer
    #: (String, Integer) -> Integer?
    def self.class_end(source, at)
      depth = 0
      while at < source.size
        case source[at]
        when "\\" then at += 1
        when "[" then depth += 1
        when "]"
          depth -= 1
          return at if depth.zero?
        end
        at += 1
      end
      nil
    end

    # matches says whether the app may define a method that matches (`=~` or
    # `match`) itself.
    # @rbs matches: ^() -> bool
    # @rbs &text: (String) -> String?
    #: (^() -> bool) { (String) -> String? } -> void
    def initialize(matches, &text)
      @matches = matches
      @text = text
      @trees = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def given?(diagnostic)
      return false unless diagnostic.message.match?(/\AType `\((?:::String \| nil|nil \| ::String)\)` does not have method/)

      program = @trees[diagnostic.path] ||= Prism.parse(@text.call(diagnostic.path) || "").value
      way = down(program) { |node| node.is_a?(Prism::CallNode) && at?(node.message_loc, diagnostic) } or return false

      call = way.last
      read = call.receiver if call.is_a?(Prism::CallNode)
      if read.is_a?(Prism::LocalVariableReadNode)
        value = value_of(read.name, way) or return false
        way = down(program) { _1.equal?(value) } or return false
        read = value
      end
      !read.nil? && variable?(read) && behind?(way, read, program) && !@matches.call
    end

    private

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> bool
    #: (Prism::Node) { (Prism::Node) -> bool } -> Array[Prism::Node]?
    def down(node, &block)
      return [node] if yield node

      node.compact_child_nodes.each do |child|
        found = down(child, &block)
        return [node, *found] if found
      end
      nil
    end

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic)
      !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def variable?(node) = node.is_a?(Prism::NumberedReferenceReadNode) || (node.is_a?(Prism::BackReferenceReadNode) && WHOLE.include?(node.name))

    # What the one write of a local gives it, where the write is a statement
    # above the read.
    # @rbs name: Symbol
    # @rbs way: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Prism::Node?
    def value_of(name, way)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return
      writes = 0
      each(around) { writes += 1 if writes?(_1, name) }
      return unless writes == 1

      way.each_cons(2) do |list, child|
        next unless list.is_a?(Prism::StatementsNode)

        list.body.take_while { !_1.equal?(child) }.each do |statement|
          case statement
          when Prism::LocalVariableWriteNode then return statement.value if statement.name == name
          when Prism::MultiWriteNode
            values = statement.value
            place = statement.lefts.index { writes?(_1, name) }
            return values.elements[place] if place && values.is_a?(Prism::ArrayNode) && values.elements.none?(Prism::SplatNode)
          end
        end
      end
      nil
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def writes?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
        node.name == name
      else false
      end
    end

    # Whether a match that gives the variable stands right in front of its
    # read: the condition around it, or a statement above it that leaves
    # where nothing matched.
    # @rbs way: Array[Prism::Node]
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Array[Prism::Node], Prism::Node, Prism::Node) -> bool
    def behind?(way, read, program)
      way.each_cons(2).reverse_each do |around, child|
        case around
        when Prism::StatementsNode
          before = around.body.take_while { !_1.equal?(child) }.reverse
          left = before.take_while { !calls?(_1) }.size
          test = before[left]
          return matched(test, read, program) if test
        when Prism::IfNode
          return child.equal?(around.statements) && matches?(around.predicate, read, program)
        when Prism::AndNode
          return matches?(around.left, read, program) if child.equal?(around.right)
        when Prism::CallNode, Prism::ArgumentsNode, Prism::MultiWriteNode, Prism::ArrayNode, Prism::LocalVariableWriteNode, Prism::ParenthesesNode, Prism::EmbeddedStatementsNode, Prism::InterpolatedStringNode
          return false if around.compact_child_nodes.take_while { !_1.equal?(child) }.any? { calls?(_1) }
          # A block runs when the call says so.
          return false if around.is_a?(Prism::CallNode) && child.equal?(around.block)
        else return false
        end
      end
      false
    end

    # @rbs statement: Prism::Node
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node, Prism::Node) -> bool
    def matched(statement, read, program)
      return false unless statement.is_a?(Prism::UnlessNode) && statement.else_clause.nil?

      last = statement.statements&.body&.last
      leaves = LEAVES.include?(last.class) || (last.is_a?(Prism::CallNode) && last.name == :raise && last.receiver.nil?)
      leaves && matches?(statement.predicate, read, program)
    end

    # Whether the last thing a condition that holds did is such a match.
    # @rbs test: Prism::Node
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node, Prism::Node) -> bool
    def matches?(test, read, program)
      return matches?(test.right, read, program) if test.is_a?(Prism::AndNode)
      return false unless test.is_a?(Prism::CallNode) && test.name == :=~

      pattern = [test.receiver, test.arguments&.arguments&.first].filter_map { pattern_of(_1, program) }.first or return false
      return true unless read.is_a?(Prism::NumberedReferenceReadNode)

      !pattern.extended? && self.class.always?(source_of(pattern), read.number)
    end

    # The pattern a node is: written out, or a constant that the file writes
    # once, with one.
    # @rbs node: Prism::Node?
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node) -> (Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode)?
    def pattern_of(node, program)
      return node if node.is_a?(Prism::RegularExpressionNode) || node.is_a?(Prism::InterpolatedRegularExpressionNode)
      return unless node.is_a?(Prism::ConstantReadNode)

      writes = [] #: Array[Prism::ConstantWriteNode]
      each(program) { writes << _1 if _1.is_a?(Prism::ConstantWriteNode) && _1.name == node.name }
      value = writes.first&.value
      value if writes.one? && (value.is_a?(Prism::RegularExpressionNode) || value.is_a?(Prism::InterpolatedRegularExpressionNode))
    end

    # @rbs pattern: Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode
    #: (Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode) -> String
    def source_of(pattern)
      return pattern.content if pattern.is_a?(Prism::RegularExpressionNode)

      pattern.parts.map { |part| part.is_a?(Prism::StringNode) ? part.content : FILLED }.join
    end

    # Whether the node runs a method, or a `case`, which may match.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def calls?(node)
      each(node) { |one| return true unless QUIET.include?(one.class) }
      false
    end

    # The code that runs no method.
    QUIET = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableReadNode, Prism::LocalVariableTargetNode, Prism::MultiWriteNode, Prism::ArrayNode, Prism::NumberedReferenceReadNode,
      Prism::BackReferenceReadNode, Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::SelfNode, Prism::InstanceVariableReadNode,
      Prism::InstanceVariableWriteNode
    ].freeze #: Array[Class]

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
