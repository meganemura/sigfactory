# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "literal_constants"

module Sigfactory
  # Pure: the app's Ruby texts by path in, the paths of the scripts that run
  # in a process of their own and never with the app's code out, as a
  # `bin/bench` that starts containers and reads their output. What such a
  # script does to a constant by a hidden name reaches no read in the app
  # (LiteralConstants).
  #
  # A script is one whose first line names Ruby and whose name has no ending,
  # so that `require` never finds it. Two questions decide, and each takes
  # the spelling for an answer, whichever call may read it: does a text of
  # the app spell the script's name, and does the script spell the path of a
  # Ruby file of the app. A script that looks into folders, or that hands a
  # path it computes to a call that runs a file, is none.
  #
  # It knows Prism and nothing of files or Rails.
  module OwnScripts
    # A first line with no option, since `-I` and `-r` name code as well.
    FIRST = %r{\A\#!(?:\S*/env[ \t]+ruby|\S*/ruby)[ \t]*$}n #: Regexp

    # Ruby's load path. With it as it stands, a name with no folder finds a
    # library.
    PATHS = %i[$: $LOAD_PATH $-I].freeze #: Array[Symbol]

    # The calls that run a file, or code, by what they are given.
    RUNS = %i[require require_relative load autoload import load_rakefile eval_gemfile apply gemspec path git_source eval class_eval module_eval instance_eval].freeze #: Array[Symbol]

    # What looks into folders.
    FOLDERS = %w[Dir Find Pathname FileList Rake].freeze #: Array[String]

    # texts and trees are the app's Ruby files, and others the texts of its
    # other files, templates among them.
    # @rbs texts: Hash[String, String]
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs others: Array[String]
    #: (Hash[String, String], Hash[String, Prism::Node], Array[String]) -> Set[String]
    def self.of(texts, trees, others)
      asked = trees.select { |path, _| File.extname(path).empty? && texts.fetch(path).b.match?(FIRST) }
      return Set.new if asked.empty?

      ends = trees.keys.flat_map { ends(_1) }.to_set
      asked = asked.select { |path, tree| alone?(tree, ends - ends(path)) }.keys
      return Set.new if asked.empty?

      spelled = trees.transform_values { strings(_1) }
      asked.reject do |path|
        folder, name = File.split(path)
        said = ->(text) { text.b.match?(%r{(?:\A|/)#{Regexp.escape(name)}\z|#{Regexp.escape("#{folder}/")}(?:#{Regexp.escape(name)}\b|[*?\[\{]|\z)}n) } #: ^(String) -> bool
        spelled.any? { |other, strings| other != path && strings.any?(&said) } || others.any? { _1.b.include?(path.b) }
      end.to_set
    end

    # The ways to end a path with the file's, with and without `.rb`. The
    # name alone is one with `.rb`: without it, it is any word.
    #: (String) -> Array[String]
    def self.ends(path)
      parts = path.delete_suffix(".rb").split("/")
      found = parts.each_index.map { (_ = parts.drop(_1)).join("/") }
      path.end_with?(".rb") ? found[0...-1].to_a + found.map { "#{_1}.rb" } : found
    end
    private_class_method :ends

    # Whether the script names no file of the app and hands no call that
    # runs one a value that it computes.
    # @rbs tree: Prism::Node
    # @rbs ends: Set[String]
    #: (Prism::Node, Set[String]) -> bool
    def self.alone?(tree, ends)
      return false if strings(tree).flat_map(&:split).any? { |word| ends.include?(word.delete_prefix("./").gsub(%r{\A(?:\.\./)+|\A/+}, "")) }

      nodes = [tree] #: Array[Prism::Node]
      nodes.none? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantReadNode then FOLDERS.include?(node.name.to_s)
        when Prism::CallNode
          arguments = node.arguments&.arguments || []
          named = ClosedWorld::SENDS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
          node.name == :__dir__ || (node.receiver.nil? && (RUNS.include?(node.name) || named) && !arguments.all?(Prism::StringNode)) || (named && !arguments.first.is_a?(Prism::SymbolNode))
        when Prism::GlobalVariableReadNode then PATHS.include?(node.name)
        when Prism::SourceFileNode, Prism::BlockArgumentNode then true
        when Prism::AssocNode then node.key.is_a?(Prism::SymbolNode) && %w[path gemspec].include?(node.key.unescaped)
        else false
        end
      end
    end
    private_class_method :alone?

    # What the text spells in strings and symbols.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.strings(tree)
      found = [] #: Array[String]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        found << node.unescaped.scrub if node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)
      end
      found.uniq
    end
    private_class_method :strings
  end
end
