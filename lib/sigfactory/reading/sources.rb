# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../inputs"
require_relative "../trees"
require_relative "values"

module Sigfactory
  module Reading
    # The texts behind the places that the booted app gives: the def at a
    # place with the names it is written in, or what a line of a macro makes
    # there. A def whose text does not show that it is the one the app runs,
    # as one under a condition, is none. It parses each file once, and only
    # when it is asked of it.
    class Sources
      # A def, with the class and module names around it, innermost first.
      Def = Data.define(
        :node, #: Prism::DefNode
        :nesting #: Array[String]
      )
      # The reader of a variable that attr_reader makes.
      Reads = Data.define(
        :variable #: Symbol
      )
      # What `delegate` makes: the call goes to another object.
      Forwards = Data.define(
        :to, #: String
        :optional #: bool
      )

      # The calls that hand a def on as it is.
      WRAPS = %i[private public protected module_function private_class_method public_class_method class_methods].freeze #: Array[Symbol]

      # @rbs @compare: bool
      # @rbs @trees: Hash[String, Prism::ProgramNode?]
      # @rbs @macros: Hash[String, Hash[Integer, Array[Prism::CallNode]]]
      # @rbs @defs: Hash[String, Unknown | Hash[[Integer, Symbol], Unknown | Def]]
      # @rbs @found: Hash[[String, Integer, Symbol], Unknown | Def | Reads | Forwards]

      # The constant lookup path omits singleton classes. When comparing
      # two definitions we also need each class << self in its exact place.
      #: (?compare: bool) -> void
      def initialize(compare: false)
        @compare = compare
        @trees = {}
        @macros = {}
        @defs = {}
        @found = {}
      end

      # @rbs path: String
      #: (String) -> Prism::ProgramNode?
      def tree(path)
        return @trees[path] if @trees.key?(path)

        parsed = Trees.parse(Inputs.text(path))
        @trees[path] = (parsed.value if parsed.success?)
      rescue SystemCallError
        @trees[path] = nil
      end

      # @rbs place: [String, Integer, Symbol]
      #: ([String, Integer, Symbol]) -> (Unknown | Def | Reads | Forwards)
      def at(place)
        @found[place] ||= begin
          path, line, name = place
          defs = (@defs[path] ||= defs(path))
          defs.is_a?(Unknown) ? defs : defs[[line, name]] || made(path, line, name) || Values.unknown("#{name} is made by code that runs (#{File.basename(path)}:#{line})")
        end
      end

      # @rbs path: String
      #: (String) -> (Unknown | Hash[[Integer, Symbol], Unknown | Def])
      def defs(path)
        root = tree(path)
        return Values.unknown("#{File.basename(path)} is not read") unless root

        found = {} #: Hash[[Integer, Symbol], Unknown | Def]
        refined = false
        queue = [[root, [], true]] #: Array[[Prism::Node, Array[String], bool]]
        while (node, nesting, plain = queue.shift)
          case node
          when Prism::ClassNode, Prism::ModuleNode
            queue << [node.body, [node.constant_path.slice, *nesting], plain] if node.body
            next
          when Prism::SingletonClassNode
            scope = @compare ? ["<<self", *nesting] : nesting
            queue << [node.body, scope, plain && node.expression.is_a?(Prism::SelfNode)] if node.body
            next
          when Prism::DefNode
            key = [node.location.start_line, node.name] #: [Integer, Symbol]
            found[key] = found.key?(key) || !plain ? Values.unknown("#{node.name} is written where the boot chose it") : Def.new(node: node, nesting: nesting)
            queue << [node.body, nesting, false] if node.body
            next
          when Prism::CallNode
            refined ||= node.name == :using && node.receiver.nil?
            plain &&= node.receiver.nil? && WRAPS.include?(node.name)
          when Prism::ProgramNode, Prism::StatementsNode, Prism::ArgumentsNode, Prism::BlockNode, Prism::ParenthesesNode
            nil
          else
            plain = false
          end
          node.compact_child_nodes.each { queue << [_1, nesting, plain] }
        end
        refined ? Values.unknown("#{File.basename(path)} uses refinements") : found
      end
      private :defs

      # What a macro on the line makes under the name.
      # @rbs path: String
      # @rbs line: Integer
      # @rbs name: Symbol
      #: (String, Integer, Symbol) -> (Reads | Forwards)?
      def made(path, line, name)
        root = tree(path) or return nil
        # One file can supply many readers. Keep calls on the same line in
        # traversal order so that the last matching macro still wins.
        lines = @macros[path] ||= begin
          calls = {} #: Hash[Integer, Array[Prism::CallNode]]
          Sources.walk(root) do |node|
            next unless node.is_a?(Prism::CallNode) && node.receiver.nil?
            next unless %i[attr_reader attr_accessor delegate].include?(node.name)

            (calls[node.location.start_line] ||= []) << node
          end
          calls
        end
        found = nil #: (Reads | Forwards)?
        lines.fetch(line, []).each do |node|
          arguments = node.arguments&.arguments || []
          next unless arguments.any? { Sources.word(_1) == name.to_s }

          case node.name
          when :attr_reader, :attr_accessor then found = Reads.new(variable: :"@#{name}")
          when :delegate then found = forwards(arguments) || found
          end
        end
        found
      end
      private :made

      # @rbs arguments: Array[Prism::Node]
      #: (Array[Prism::Node]) -> Forwards?
      def forwards(arguments)
        options = {} #: Hash[String, Prism::Node]
        last = arguments.last
        elements = last.is_a?(Prism::KeywordHashNode) ? last.elements : [] #: Array[Prism::AssocNode | Prism::AssocSplatNode]
        elements.each do |element|
          key = element.is_a?(Prism::AssocNode) && Sources.word(element.key)
          return nil unless key && element.is_a?(Prism::AssocNode)

          options[key] = element.value
        end
        optional = options["allow_nil"]
        to = options["to"]&.then { Sources.word(_1) }
        return nil if to.nil? || options.key?("prefix")
        return nil unless optional.nil? || optional.is_a?(Prism::TrueNode) || optional.is_a?(Prism::FalseNode)

        Forwards.new(to: to, optional: optional.is_a?(Prism::TrueNode))
      end
      private :forwards

      # The text of a symbol or a string written there.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def self.word(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

      # @rbs node: Prism::Node
      # @rbs &: (Prism::Node) -> void
      #: (Prism::Node) { (Prism::Node) -> void } -> void
      def self.walk(node, &)
        yield node
        node.compact_child_nodes.each { walk(_1, &) }
      end

      # @rbs node: Prism::Node
      # @rbs &: (Prism::Node) -> boolish
      #: (Prism::Node) { (Prism::Node) -> boolish } -> bool
      def self.any?(node, &)
        return true if yield node

        node.compact_child_nodes.any? { any?(_1, &) }
      end
    end
  end
end
