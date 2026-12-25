# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # Finds the refusals of a nil that a test gives a column the table keeps
  # from holding one:
  #
  #     order = Order.new(number: nil)
  #     refute order.valid?
  #
  # `new` takes the nil: only a row written out needs the value, and the test
  # asks for just that. A nil written out as such is meant, so in a test it
  # names no mistake. `create!` and `save!` write the row, and code outside
  # the tests is not asked about.
  #
  # `written` gives the text with `raise` in place of each such nil, which the
  # checker takes for any type. It then says what is left of its refusals, so
  # a misspelled column and a wrong value of another column stay refused. The
  # caller says which columns take a nil: one whose writer the app defines
  # does only where that writer does (takes_nil?).
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class NilGiven
    REFUSED = /\ACannot find compatible overloading of method `new` of type `singleton\(::(\S+)\)`/ #: Regexp

    # The methods of Rails that `new` hands a column's value through. Where the
    # app defines one of them, what it does with a nil is not known.
    STORES = %w[[]= write_attribute _write_attribute assign_attributes attributes= assert_valid_value].freeze #: Array[String]

    # What nil answers as any other value does, where a writer calls it.
    ANSWERS = %i[blank? nil? presence present? to_s try].to_set.freeze #: Set[Symbol]

    # @rbs @text: String
    # @rbs @takes: ^(String, String) -> bool
    # @rbs @calls: Array[[Diagnostic, Prism::CallNode, Prism::Node, Array[Prism::NilNode]]]

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = REFUSED.match?(diagnostic.message)

    # Whether the writer that a text defines on the line takes a nil as Rails'
    # own does: it hands the value on as it is, or only calls on it what nil
    # answers too.
    # @rbs text: String
    # @rbs line: Integer
    # @rbs name: String
    #: (String, Integer, String) -> bool
    def self.takes_nil?(text, line, name)
      writer = Trees.parse(text).value.breadth_first_search { _1.is_a?(Prism::DefNode) && _1.name.to_s == name && _1.location.start_line == line }
      return false unless writer.is_a?(Prism::DefNode)

      parameters = writer.parameters
      only = parameters&.requireds&.first
      return false unless parameters && only.is_a?(Prism::RequiredParameterNode) && parameters.compact_child_nodes.size == 1

      harmless?(writer.body, only.name)
    end

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.harmless?(node, name)
      case node
      when nil then true
      when Prism::LocalVariableReadNode then node.name != name
      when Prism::CallNode
        receiver = node.receiver
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        given = given[0...-1] || [] if store?(node, name)
        safe = read?(receiver, name) ? node.safe_navigation? || ANSWERS.include?(node.name) : harmless?(receiver, name)
        safe && given.all? { harmless?(_1, name) } && harmless?(node.block, name)
      else node.compact_child_nodes.all? { harmless?(_1, name) }
      end
    end
    private_class_method :harmless?

    # Whether the call is `self[:name] = value`, which stores what it is given.
    # @rbs node: Prism::CallNode
    # @rbs name: Symbol
    #: (Prism::CallNode, Symbol) -> bool
    def self.store?(node, name)
      node.receiver.is_a?(Prism::SelfNode) && node.name == :[]= && read?(node.arguments&.arguments&.last, name)
    end
    private_class_method :store?

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.read?(node, name) = node.is_a?(Prism::LocalVariableReadNode) && node.name == name
    private_class_method :read?

    # takes says, by a model and a column, whether `new` takes a nil for it.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    # @rbs takes: ^(String, String) -> bool
    #: (String, Array[Diagnostic], ^(String, String) -> bool) -> void
    def initialize(text, refused, takes)
      @text = text
      @takes = takes
      rows = refused.group_by(&:line)
      @calls = []
      find(Trees.parse(text).value, nil) do |node, scope|
        only, *more = rows[node.location.start_line]
        next unless only && more.empty? && only.column == node.location.start_character_column

        nils = nils(node, only.message[REFUSED, 1].to_s)
        @calls << [only, node, scope, nils] unless nils.empty?
      end
    end

    # The text the checker is to read, or nil where it holds no such nil.
    #: () -> String?
    def written
      return if @calls.empty?

      bytes = @text.b
      @calls.flat_map(&:last).sort_by { -_1.location.start_offset }.each { bytes[_1.location.start_offset, 3] = "raise" }
      bytes.force_encoding(@text.encoding)
    end

    # The refusals that the checker takes back once it reads that text. One
    # stays where the text brings a refusal of its own into the block or def
    # around it: the checker gives a refused call no type, so in
    # `Order.new(number: nil).nmae` the nil is all it speaks of.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, _1.id, _1.message] }
      left = after.to_set { [_1.line, _1.id, _1.message] }
      came = after.reject { known.include?([_1.line, _1.id, _1.message]) }.map(&:line)
      @calls.filter_map do |row, _, scope, _|
        next if left.include?([row.line, row.id, row.message])

        row if came.none? { _1.between?(scope.location.start_line, scope.location.end_line) }
      end
    end

    private

    # Each call of `new` on a constant, with the innermost block or def, or
    # else the file, around it.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node?
    # @rbs &block: (Prism::CallNode, Prism::Node) -> void
    #: (Prism::Node, Prism::Node?) { (Prism::CallNode, Prism::Node) -> void } -> void
    def find(node, scope, &block)
      scope = node if scope.nil? || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::DefNode)
      if node.is_a?(Prism::CallNode) && node.name == :new && [Prism::ConstantReadNode, Prism::ConstantPathNode].include?(node.receiver.class)
        yield node, scope
      end
      node.compact_child_nodes.each { find(_1, scope, &block) }
    end

    # The nils that the call gives columns by their names.
    # @rbs node: Prism::CallNode
    # @rbs model: String
    #: (Prism::CallNode, String) -> Array[Prism::NilNode]
    def nils(node, model)
      last = node.arguments&.arguments&.last
      return [] unless last.is_a?(Prism::KeywordHashNode)

      last.elements.filter_map do |pair|
        next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && (value = pair.value).is_a?(Prism::NilNode)

        value if @takes.call(model, key.unescaped)
      end
    end
  end
end
