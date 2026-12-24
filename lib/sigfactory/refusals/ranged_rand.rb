# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # Finds the refusals of a nil that `rand(1..6)` cannot give. The signature
  # of Ruby's own `rand` says that a range may give nil, since an empty one
  # does. A range written with two numbers shows whether it is empty.
  #
  # `written` gives the text with a number in place of each such range,
  # `rand(1   )`, for which the signature has no nil. Every line and column
  # stays. The checker then says what is left of its refusals, so a method
  # that a number lacks stays refused. Only a refusal of the call itself, or
  # of a local that holds it and has no other write, may go: the checker
  # does not follow every write of a local, and such a value may be nil.
  #
  # It is pure: texts, the calls the checker found, and the diagnostics in.
  # It knows Prism and nothing of Steep or files.
  class RangedRand
    # Ruby's own method, as the checker names it, and what may be written in
    # front of it.
    OWN = %w[::Kernel#rand ::Kernel.rand].freeze #: Array[String]
    RECEIVERS = [nil, "Kernel", "::Kernel"].freeze #: Array[String?]

    NAMED = /\A\s*rand\s*\z|(?:\bdef\b.*|\balias\b.*|[:"'])rand\b/ #: Regexp

    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @text: String
    # @rbs @program: Prism::Node
    # @rbs @reached: Hash[Integer, Array[String]]

    # Whether a text may put another method in place of Ruby's: it defines
    # one of the name, or holds a string that is the name or is code that
    # may give it to a method. A sentence with the word in it does not, and
    # neither does the key of `params[:rand]`.
    # @rbs text: String
    #: (String) -> bool
    def self.replaced?(text)
      return false unless text.match?(/\brand\b/)

      waiting = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        case node
        when Prism::DefNode then return true if node.name == :rand
        when Prism::SymbolNode, Prism::StringNode then return true if NAMED.match?(node.unescaped.scrub)
        end
        inner = node.compact_child_nodes
        inner = inner.reject { _1.equal?(node.arguments) } if node.is_a?(Prism::CallNode) && node.name == :[] && key?(node.arguments)
        waiting.concat(inner)
      end
      false
    end

    # @rbs arguments: Prism::ArgumentsNode?
    #: (Prism::ArgumentsNode?) -> bool
    def self.key?(arguments) = (arguments&.arguments || []).all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
    private_class_method :key?

    # Whether the checker may have refused the code for the nil of a `rand`.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic)
      diagnostic.message.match?(/\(::(?:Integer|Float) \| nil\)|\(nil \| ::(?:Integer|Float)\)/) || diagnostic.id == "Ruby::UnresolvedOverloading"
    end

    # The text of a file, and the calls the checker found in it.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> void
    def initialize(text, calls)
      @text = text
      @program = Trees.parse(text).value
      # A call has no column, so every `rand` of a line must agree.
      @reached = calls.select { _1.name == "rand" }.group_by(&:line).transform_values { |rows| rows.flat_map(&:reached).uniq }
    end

    # The text the checker is to read, or nil where it holds no such range.
    #: () -> String?
    def written
      found = [] #: Array[Prism::Node]
      waiting = [@program] #: Array[Prism::Node]
      while (node = waiting.shift)
        range = range_of(node)
        found << range if range
        waiting.concat(node.compact_child_nodes)
      end
      return if found.empty?

      bytes = @text.b
      # `rand(0)` gives a Float, and any other whole number an Integer.
      found.each do |range|
        location = range.location
        number = range.is_a?(Prism::RangeNode) && range.left.is_a?(Prism::FloatNode) ? "0" : "1"
        bytes[location.start_offset...location.end_offset] = number.ljust(location.end_offset - location.start_offset)
      end
      bytes.force_encoding(@text.encoding)
    end

    # The refusals of a nil that the checker takes back once it reads the
    # numbers: before holds what it said of the file, and after of the written
    # text. A def with a refusal that only the written text has keeps all of
    # its own: the checker gives a refused call no type, so in
    # `rand(1..6).succ.nmae` the nil is all it speaks of.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, _1.column, _1.id] }
      left = after.to_set { [_1.line, _1.column, _1.id] }
      came = after.reject { known.include?([_1.line, _1.column, _1.id]) }.map(&:line)
      before.select do |row|
        next false if left.include?([row.line, row.column, row.id]) || !RangedRand.may?(row)

        scope = scope_of(row) or next false
        came.none? { _1.between?(scope.location.start_line, scope.location.end_line) }
      end
    end

    private

    # The scope of locals around the refused call, where it is one on such a
    # number, or one that takes it.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> Prism::Node?
    def scope_of(row)
      at = [row.line, row.column] #: [Integer, Integer]
      found = each_with_scope(@program, @program).find do |node, scope|
        case node
        when Prism::CallNode
          selector = node.message_loc
          next true if number?(node, scope) && start(node.location) == at
          next false unless selector && [start(selector), start(node.location)].include?(at)

          case row.id
          when "Ruby::NoMethod" then row.message.end_with?("does not have method `#{node.name}`") && number?(node.receiver, scope)
          when "Ruby::UnresolvedOverloading" then row.message.include?("`#{node.name}`") && (node.arguments&.arguments || []).any? { number?(_1, scope) }
          else false
          end
        when Prism::LocalVariableReadNode then start(node.location) == at && number?(node, scope)
        else false
        end
      end
      found&.last
    end

    # Each node with the innermost scope of locals around it.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    #: (Prism::Node, Prism::Node) -> Array[[Prism::Node, Prism::Node]]
    def each_with_scope(node, scope)
      inner = SCOPES.include?(node.class) ? node : scope
      [[node, scope], *node.compact_child_nodes.flat_map { each_with_scope(_1, inner) }]
    end

    # @rbs location: Prism::Location
    #: (Prism::Location) -> [Integer, Integer]
    def start(location) = [location.start_line, location.start_character_column]

    # Whether the node is `rand` of such a range, or a local that holds it
    # and that nothing else in the scope writes.
    # @rbs node: Prism::Node?
    # @rbs scope: Prism::Node
    #: (Prism::Node?, Prism::Node) -> bool
    def number?(node, scope)
      return !range_of(node).nil? unless node.is_a?(Prism::LocalVariableReadNode)

      # A Binding writes a local with no write in the text.
      return false if @text.match?(/\b(?:binding|\w*eval)\b/)

      written = writes(scope, node.name)
      only = written.first
      written.size == 1 && only.is_a?(Prism::LocalVariableWriteNode) && !range_of(only.value).nil? &&
        only.location.end_offset <= node.location.start_offset
    end

    # The range of numbers that a call of Ruby's own `rand` takes and that
    # is not empty.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::RangeNode?
    def range_of(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :rand && node.block.nil? && !node.safe_navigation?

      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      range = given.first
      range = range.body.then { _1.is_a?(Prism::StatementsNode) && _1.body.size == 1 ? _1.body.first : nil } if range.is_a?(Prism::ParenthesesNode)
      return unless given.size == 1 && range.is_a?(Prism::RangeNode) && RECEIVERS.include?(node.receiver&.slice) && own?(node.location.start_line)

      first = number_of(range.left)
      last = number_of(range.right)
      return if first.nil? || last.nil? || first.class != last.class

      range if range.exclude_end? ? first < last : first <= last
    end

    # @rbs line: Integer
    #: (Integer) -> bool
    def own?(line)
      reached = @reached.fetch(line, [])
      !reached.empty? && (reached - OWN).empty?
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> (Integer | Float)?
    def number_of(node)
      case node
      when Prism::IntegerNode, Prism::FloatNode then node.value
      end
    end

    # Each node that gives the local a value, also as a parameter.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Node]
    def writes(node, name)
      found = node.compact_child_nodes.flat_map { writes(_1, name) }
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
           Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        found.unshift(node) if node.name == name
      end
      found
    end
  end
end
