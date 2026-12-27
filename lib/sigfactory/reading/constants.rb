# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../inputs"
require_relative "../trees"
require_relative "classes"
require_relative "sources"
require_relative "values"

module Sigfactory
  module Reading
    # Where a constant of a library gets its value: the one plain line of its
    # file that writes it, in the place that the booted app names. It says
    # nothing of a constant that another line may write, or that a text of the
    # app names. It evaluates nothing: what the line gives is the reader's to
    # say.
    class Constants
      # The value of the line, with the class and module names around it,
      # innermost first.
      Line = Data.define(
        :value, #: Prism::Node
        :nesting #: Array[String]
      )
      # The parts of a text that run once, in the order they are written.
      PLAIN = [Prism::ProgramNode, Prism::StatementsNode].freeze #: Array[singleton(Prism::Node)]
      WRITES = [Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode].freeze #: Array[singleton(Prism::Node)]
      PATH_WRITES = [Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode].freeze #: Array[singleton(Prism::Node)]
      # The calls that change a constant of another module.
      SETS = /\b(?:const_set|remove_const)\b/ #: Regexp
      # The last name of a constant in a string or a symbol.
      NAME = /[[:upper:]]\w*/ #: Regexp

      # @rbs @classes: Classes
      # @rbs @sources: Sources
      # @rbs @own: Set[String]
      # @rbs @pages: Array[String]
      # @rbs @named: Set[String]?
      # @rbs @lines: Hash[String, Unknown | Line]

      # @rbs classes: Classes
      # @rbs sources: Sources
      # @rbs own: Set[String] -- the app's texts, by their full paths
      # @rbs pages: Array[String] -- the code of its templates
      #: (Classes, Sources, own: Set[String], pages: Array[String]) -> void
      def initialize(classes, sources, own:, pages:)
        @classes = classes
        @sources = sources
        @own = own
        @pages = pages
        @named = nil
        @lines = {}
      end

      # @rbs path: String -- the constant's name in full
      #: (String) -> (Unknown | Line)
      def line(path) = @lines[path] ||= found(path)

      # @rbs path: String
      #: (String) -> (Unknown | Line)
      def found(path)
        file = @classes.values[path]&.first
        last = path.split("::").last.to_s
        return Values.unknown("constant #{path}") if file.nil? || @own.include?(file)
        return Values.unknown("a text names the constant #{last}") if named.include?(last)

        root = @sources.tree(file)
        return Values.unknown("#{File.basename(file)} is not read") unless root

        lines, elsewhere = writes(root, last.to_sym)
        line = lines.fetch(path, []).first
        return Values.unknown("constant #{path} is written where the boot chose it") if elsewhere || line.nil? || lines.fetch(path).size > 1

        line
      end
      private :found

      # The plain writes of the name, by the constant's name in full, and
      # whether the text writes it in another way, as in a string of code.
      # @rbs root: Prism::Node
      # @rbs last: Symbol
      #: (Prism::Node, Symbol) -> [Hash[String, Array[Line]], bool]
      def writes(root, last)
        lines = {} #: Hash[String, Array[Line]]
        assignment = /\b#{last}\s*(?:[^\s=\w]{1,2})?=(?![=~>])/
        elsewhere = false
        queue = [[root, [], true]] #: Array[[Prism::Node, Array[String], bool]]
        while (node, nesting, plain = queue.shift)
          if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            queue << [node.body, [node.constant_path.slice, *nesting], plain] if node.body
            next
          elsif node.is_a?(Prism::ConstantWriteNode) && node.name == last && plain
            (lines[[*nesting.reverse, last].join("::").delete_prefix("::")] ||= []) << Line.new(value: node.value, nesting: nesting)
          elsif written(node) == last || Sources.word(node)&.match?(assignment)
            elsewhere = true
          end
          node.compact_child_nodes.each { |child| queue << [child, nesting, plain && PLAIN.include?(node.class)] }
        end
        [lines, elsewhere]
      end
      private :writes

      # The last name of the constant that the node writes.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Symbol?
      def written(node)
        if WRITES.include?(node.class) then (_ = node).name
        elsif PATH_WRITES.include?(node.class) then (_ = node).target.name
        end
      end
      private :written

      # The last names of the constants that a text of the app writes, or that
      # it names in a string or a symbol, as `const_set` and `stub_const` take
      # them, with those that a library names so beside such a call.
      #: () -> Set[String]
      def named
        @named ||= begin
          trees = @own.filter_map { @sources.tree(_1) }
          trees.concat(@pages.map { Trees.parse(_1).value })
          names = Set.new #: Set[String]
          trees.concat((@classes.loaded - @own.to_a).filter_map { |path| @sources.tree(path) if text(path).match?(SETS) })
          trees.each do |tree|
            Sources.walk(tree) do |node|
              name = written(node)
              names << name.to_s if name
              Sources.word(node).to_s.scan(NAME) { names << _1.to_s }
            end
          end
          names
        end
      end
      private :named

      # @rbs path: String
      #: (String) -> String
      def text(path)
        Inputs.text(path)
      rescue SystemCallError
        ""
      end
      private :text
    end
  end
end
