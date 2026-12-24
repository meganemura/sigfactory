# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../literal_constants"

module Sigfactory
  # Pure: the app's Ruby texts by path in, the paths of the scripts that run
  # in a process of their own and never with the app's code out, as a
  # `bin/bench` that starts containers and reads their output. What such a
  # script does to a constant by a hidden name reaches no read in the app
  # (LiteralConstants).
  #
  # A script is one whose first line names Ruby and whose name has no ending,
  # so that `require` never finds it. Three questions decide, and each takes
  # the spelling for an answer, whichever call may read it: does a text of
  # the app spell the script's name, does the script spell the path of a
  # Ruby file of the app, and does it name a constant of the app, in its own
  # code or in code that it hands on in a string. The last one counts since
  # `rails runner bin/bench` runs any script with the app, and no file says
  # so. A script that looks into folders, that hands a path it computes to a
  # call that runs a file, or that takes a constant by a name, is none.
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

    # What looks into folders, and what holds every class that Ruby loaded.
    FOLDERS = %w[Dir Find Pathname FileList Rake ObjectSpace].freeze #: Array[String]

    # What gives a constant by a name, or every class below one.
    NAMING = /\b(?:const_get|const_set|constants|constantize|safe_constantize|subclasses|descendants|ObjectSpace)\b/n #: Regexp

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
      names = trees.flat_map { |path, tree| asked.key?(path) ? [] : opened(tree) }.to_set
      asked = asked.select { |path, tree| !texts.fetch(path).b.match?(NAMING) && alone?(tree, ends - ends(path)) && !names?(tree, names) }.keys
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
      return false if strings(tree).flat_map { _1.split(%r{[^\w./]+}) }.any? { |word| spelled?(word, ends) }

      nodes = [tree] #: Array[Prism::Node]
      nodes.none? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantReadNode then FOLDERS.include?(node.name.to_s)
        when Prism::CallNode
          arguments = node.arguments&.arguments || []
          named = ClosedWorld::SENDS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
          sent = arguments.first
          given = named ? arguments.drop(1) : arguments #: Array[Prism::Node]
          runs = RUNS.include?(node.name) || (named && sent.is_a?(Prism::SymbolNode) && RUNS.any? { _1.name == sent.unescaped })
          node.name == :__dir__ || (runs && !given.all?(Prism::StringNode)) || (named && (node.receiver.nil? || !sent.is_a?(Prism::SymbolNode)))
        when Prism::GlobalVariableReadNode then PATHS.include?(node.name)
        when Prism::SourceFileNode, Prism::BlockArgumentNode then true
        when Prism::AssocNode then node.key.is_a?(Prism::SymbolNode) && %w[path gemspec].include?(node.key.unescaped)
        else false
        end
      end
    end
    private_class_method :alone?

    # Whether a word is the path of a file, from any folder above it, with
    # `.` and `..` on the way.
    # @rbs word: String
    # @rbs ends: Set[String]
    #: (String, Set[String]) -> bool
    def self.spelled?(word, ends)
      parts = File.expand_path(word, "/").split("/").drop(1)
      ends.include?(parts.join("/")) || (0...parts.size - 1).any? { ends.include?((_ = parts.drop(_1)).join("/")) }
    end
    private_class_method :spelled?

    # The last names of the classes, modules, and constants a text writes.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.opened(tree)
      found = [] #: Array[String]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode then found << node.name.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then found << node.target.name.to_s
        end
      end
      found
    end
    private_class_method :opened

    # The front of a constant's path, nil for one that begins with `::` or
    # stands on a value.
    # @rbs path: Prism::Node?
    #: (Prism::Node?) -> Prism::ConstantReadNode?
    def self.top(path)
      return path if path.is_a?(Prism::ConstantReadNode)

      top(path.parent) if path.is_a?(Prism::ConstantPathNode)
    end
    private_class_method :top

    # Whether the script names one of the constants: in its code, but for
    # one of a library's, as `Net::HTTP`, or in a string that calls it.
    # @rbs tree: Prism::Node
    # @rbs names: Set[String]
    #: (Prism::Node, Set[String]) -> bool
    def self.names?(tree, names)
      return true if strings(tree).any? { |text| text.scan(/([[:upper:]]\w*)\s*(?:&?\.|::)/).flatten.any? { |found| names.include?(found.to_s) } }

      nodes = [tree] #: Array[Prism::Node]
      nodes.any? do |node|
        case node
        when Prism::ConstantPathNode
          top = top(node)
          next names.include?(top.name.to_s) if top

          nodes.concat(node.compact_child_nodes)
          names.include?(node.name.to_s)
        else
          nodes.concat(node.compact_child_nodes)
          node.is_a?(Prism::ConstantReadNode) && names.include?(node.name.to_s)
        end
      end
    end
    private_class_method :names?

    # What the text spells in strings and symbols.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.strings(tree)
      found = [] #: Array[String]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        found << node.unescaped.scrub if node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::XStringNode)
      end
      found.uniq
    end
    private_class_method :strings
  end
end
