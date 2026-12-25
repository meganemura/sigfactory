# frozen_string_literal: true
# rbs_inline: enabled

# Which reads of a constant the booted app cannot answer for. The app and a
# library may each hold a constant of one name, and Reflect asks every class
# and module of the booted app whether a read there can find both. A read in
# another place, such as a test class, a template, or a class of a library
# that a module of the app opens again around it, gives whichever Ruby finds
# there, and the signatures know the app's alone.
#
# Boundary: texts in, names out. It lists the places that are known and
# counts every other one. It knows Prism and nothing of Steep, Rails, or
# files.

require "prism"
require_relative "trees"

module Sigfactory
  module SameNamed
    # The names, of these, that a text reads in a place that the booted app
    # did not show. held names the app's classes and modules there.
    # @rbs texts: Array[String]
    # @rbs templates: Array[String]
    # @rbs names: Set[String]
    # @rbs held: Set[String]
    #: (Array[String], Array[String], names: Set[String], held: Set[String]) -> Set[String]
    def self.unplaced(texts, templates, names:, held:)
      found = Set.new #: Set[String]
      return found if names.empty?

      any = /\b(?:#{names.map { Regexp.escape(_1) }.join("|")})\b/
      reads = Reads.new(names, held)
      # The class bodies of every text come first, since a path may name one.
      trees = texts.filter_map do |text|
        body = text.match?(/\b(?:class|module)\b|[A-Z]\w*\s*=/)
        next unless body || text.match?(any)

        tree = Trees.parse(text).value
        reads.bodies(tree, []) if body
        tree if text.match?(any)
      end
      trees.each { reads.visit(_1, [], false) }
      # A template runs in a view class, which mixes in every helper.
      templates.each do |text|
        text.scan(/((?:\w+::)*)\b(#{any})/) { |path, name| found << name.to_s if path.to_s.empty? || reads.loose?(path.to_s.delete_suffix("::")) }
      end
      found.merge(reads.found)
    end

    # Walks the trees with the class and module bodies around each read.
    class Reads
      # @rbs @names: Set[String]
      # @rbs @held: Set[String]
      # @rbs @loose: Set[String]
      # @rbs @found: Set[String]

      attr_reader :found #: Set[String]

      # @rbs names: Set[String]
      # @rbs held: Set[String]
      #: (Set[String], Set[String]) -> void
      def initialize(names, held)
        @names = names
        @held = held
        @loose = Set.new
        @found = Set.new
      end

      # Collects the last names of the classes and modules that the booted app
      # did not show, and of the constants a text writes, which may be one.
      # @rbs node: Prism::Node
      # @rbs around: Array[String?]
      #: (Prism::Node, Array[String?]) -> void
      def bodies(node, around)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          place = place(node.constant_path, around)
          @loose << last(node.constant_path.slice) unless place
          around += [place]
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode then @loose << node.name.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then @loose << last(node.target.slice)
        when Prism::ConstantPathTargetNode then @loose << last(node.slice)
        end
        node.compact_child_nodes.each { bodies(_1, around) }
      end

      # Whether the class a path names may be one that the booted app did not
      # show.
      # @rbs path: String
      #: (String) -> bool
      def loose?(path) = @loose.include?(last(path))

      # @rbs node: Prism::Node
      # @rbs around: Array[String?]
      # @rbs moved: bool -- whether self may be no class of these bodies
      #: (Prism::Node, Array[String?], bool) -> void
      def visit(node, around, moved)
        case node
        when Prism::ClassNode
          node.superclass&.then { visit(_1, around, moved) }
          node.body&.then { visit(_1, [*around, place(node.constant_path, around)], false) }
          return
        when Prism::ModuleNode
          node.body&.then { visit(_1, [*around, place(node.constant_path, around)], false) }
          return
        when Prism::SingletonClassNode
          visit(node.expression, around, moved)
          # The singleton class of anything but the class of the body around.
          own = node.expression.is_a?(Prism::SelfNode) && !moved
          node.body&.then { visit(_1, own ? around : [*around, nil], false) }
          return
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then moved = true
        when Prism::ConstantReadNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          @found << node.name.to_s if @names.include?(node.name.to_s) && around.include?(nil)
        when Prism::ConstantPathNode
          parent = node.parent
          @found << node.name.to_s if @names.include?(node.name.to_s) && parent && (!constant?(parent) || loose?(parent.slice))
        end
        node.compact_child_nodes.each { visit(_1, around, moved) }
      end

      private

      # The full name of the class a body opens, where the booted app shows
      # that name and the names around it are the bodies around the statement.
      # `class Net::HTTP` in a module of the app opens a class whose name does
      # not say so.
      # @rbs path: Prism::Node
      # @rbs around: Array[String?]
      #: (Prism::Node, Array[String?]) -> String?
      def place(path, around)
        return if around.include?(nil) || !constant?(path)

        written = path.slice.delete(" \n")
        outer = around.last
        return if outer && written.start_with?("::")

        name = [outer, written.delete_prefix("::")].compact.join("::")
        first = [outer, written.split("::").first].compact.join("::")
        name if @held.include?(name) && (outer.nil? || @held.include?(first))
      end

      # Whether a path is made of constants alone.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def constant?(node)
        return true if node.is_a?(Prism::ConstantReadNode)
        return false unless node.is_a?(Prism::ConstantPathNode)

        parent = node.parent
        parent.nil? || constant?(parent)
      end

      # @rbs path: String
      #: (String) -> String
      def last(path) = path.split("::").last.to_s.strip
    end
  end
end
