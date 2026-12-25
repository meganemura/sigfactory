# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Every def that may answer a call on self in an object of a class. A reader
  # of classes by name keeps one def a class, and follows a superclass only
  # where its name stands in the text. A type that a method keeps its hands off
  # a variable needs the others too: the class below a constant that holds the
  # class (`Twin = Deck; class Low < Twin`), or below an expression, the class
  # opened by such a constant, the first of two defs under a condition, and a
  # def on one object (`def ONE.tick`).
  #
  # Pure: texts in, defs out. It goes by the last part of each name, so two
  # classes of one last name count as one. It reads no def in a block or in
  # another def: Redefined tells of those.
  class KinDefs
    # A superclass or a constant whose class the text does not show.
    ODD = "" #: String

    # The calls that make a class of their own kind, below no class of the app.
    MAKERS = %w[Struct.new Data.define].freeze #: Array[String]

    # @rbs @above: Hash[String, Set[String]]
    # @rbs @defs: Hash[Symbol, Array[[String?, Prism::DefNode]]]
    # @rbs @reached: Hash[String, Set[String]]
    # @rbs @unnamed: bool
    # @rbs @indexed: Hash[String, Set[String]]
    # @rbs @opened: Set[String] -- every name a text sets, or opens as a class or a module

    # @rbs texts: Enumerable[String]
    #: (Enumerable[String]) -> void
    def initialize(texts)
      @above = Hash.new { |kept, name| kept[name] = Set.new }
      @defs = Hash.new { |kept, name| kept[name] = [] }
      @reached = {}
      @unnamed = false
      @indexed = Hash.new { |kept, name| kept[name] = Set.new }
      @opened = Set.new
      texts.each do |text|
        parsed = Trees.parse(text)
        read(parsed.value, nil) if parsed.success?
      end
      # What the app sets or opens may answer `[]` with any class.
      @indexed.each { |on, names| names.each { |name| @above[name] << (@opened.include?(on) ? ODD : on) } }
    end

    # The defs of the name that may run on an object of the class.
    # @rbs owner: String
    # @rbs name: Symbol
    #: (String, Symbol) -> Array[Prism::DefNode]
    def answering(owner, name) = @defs.fetch(name, []).select { |klass, _| kin?(klass, last(owner)) }.map(&:last)

    # Every def that may stand on an object of the class.
    # @rbs owner: String
    #: (String) -> Array[Prism::DefNode]
    def all(owner) = @defs.each_value.flat_map { |rows| rows.select { |klass, _| kin?(klass, last(owner)) }.map(&:last) }

    private

    # A module, or the top of a text, may stand on any object.
    # @rbs klass: String?
    # @rbs owner: String
    #: (String?, String) -> bool
    def kin?(klass, owner)
      klass.nil? || @unnamed || klass == owner || above(klass).include?(owner) || above(klass).include?(ODD) || above(owner).include?(klass)
    end

    # @rbs klass: String
    #: (String) -> Set[String]
    def above(klass)
      @reached[klass] ||= begin
        found = Set.new #: Set[String]
        queue = [klass] #: Array[String]
        queue.each { |name| @above.fetch(name, Set.new).each { |one| queue << one if found.add?(one) } }
        found
      end
    end

    # @rbs node: Prism::Node
    # @rbs klass: String?
    #: (Prism::Node, String?) -> void
    def read(node, klass)
      case node
      when Prism::ClassNode
        name = last(node.constant_path.slice)
        @opened << name
        holds(name, node.superclass) if node.superclass
        node.body&.then { read(_1, name) }
        return
      when Prism::ModuleNode
        @opened << last(node.constant_path.slice)
        node.body&.then { read(_1, nil) }
        return
      when Prism::BlockNode, Prism::LambdaNode then return constants(node)
      when Prism::SingletonClassNode
        # The one object may be of any class.
        return constants(node) if node.expression.is_a?(Prism::SelfNode)

        constants(node.expression)
        node.body&.then { read(_1, nil) }
        return
      when Prism::DefNode
        @defs[node.name] << [node.receiver ? nil : klass, node] unless node.receiver.is_a?(Prism::SelfNode)
        return constants(node)
      end
      constant(node)
      node.compact_child_nodes.each { read(_1, klass) }
    end

    # Reads a part for the constants it sets alone.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def constants(node)
      constant(node)
      node.compact_child_nodes.each { constants(_1) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def constant(node)
      case node
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
        holds(node.name.to_s, node.value)
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        holds(node.target.name.to_s, node.value)
      when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        @opened << node.name.to_s
        @above[node.name.to_s] << ODD
      when Prism::CallNode
        return unless node.name == :const_set

        name, value = node.arguments&.arguments
        if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) then holds(name.unescaped, value)
        else @unnamed = true
        end
      end
    end

    # @rbs name: String
    # @rbs value: Prism::Node?
    #: (String, Prism::Node?) -> void
    def holds(name, value)
      @opened << name
      # `ActiveRecord::Migration[8.1]` gives a class of the constant.
      if value.is_a?(Prism::CallNode) && value.name == :[] && (on = value.receiver).is_a?(Prism::ConstantPathNode) &&
         (given = value.arguments&.arguments) && given.one? && (given.first.is_a?(Prism::FloatNode) || given.first.is_a?(Prism::IntegerNode))
        @indexed[last(on.slice)] << name
        return
      end
      found = below(value)
      @above[name] << found unless found.nil?
    end

    # The class that a superclass or a value gives, nil where it is of no class
    # of the app.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def below(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then last(node.slice)
      when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RegularExpressionNode, Prism::InterpolatedStringNode,
           Prism::ArrayNode, Prism::HashNode, Prism::RangeNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::LambdaNode then nil
      when Prism::CallNode
        on = node.receiver
        made = "#{on&.slice&.delete_prefix("::")}.#{node.name}"
        given = node.arguments&.arguments&.first
        if node.name == :freeze then below(on)
        elsif MAKERS.include?(made) then nil
        elsif made == "Class.new" then given && below(given)
        else ODD
        end
      else ODD
      end
    end

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s
  end
end
