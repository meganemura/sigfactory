# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "literal"
require_relative "trees"

module Sigfactory
  # Where a text lets a loader build an object of the app's from data: with no
  # initialize, and with whatever the data says in its variables. It is pure:
  # the nodes of a tree in, parents first, whether each is such a place out.
  # Outline (a variable may then hold anything) and Assigned (an object may
  # lack what initialize writes) both ask it, so the two agree on what counts.
  #
  # A loader is reached through its constant, so every use of the constant
  # counts but the calls listed here. What is left is what the app tells a
  # loader of a library, by an option or by a hook of the class. It knows Prism
  # and nothing of files or of which Psych the app loads.
  class Loaders
    # Build any class from their data.
    REVIVERS = %w[Marshal Oj Ox].to_set.freeze #: Set[String]
    YAMLS = %w[YAML Psych].to_set.freeze #: Set[String]

    # The calls of YAML that build plain classes and those a keyword permits.
    # From Psych 4 on, which every supported Ruby has, `load` is one. parse is
    # not here, since `to_ruby` of what it gives builds any class.
    LOADS = %i[load load_file safe_load safe_load_file safe_load_stream].to_set.freeze #: Set[Symbol]
    DUMPS = %i[dump safe_dump dump_stream].to_set.freeze #: Set[Symbol]

    # The options that list the classes YAML may build, of a load and of
    # Active Record's columns, and the ones that let it build any.
    PERMITS = %i[permitted_classes yaml_column_permitted_classes].to_set.freeze #: Set[Symbol]
    UNSAFE = %i[use_yaml_unsafe_load unsafe_load].to_set.freeze #: Set[Symbol]

    # A class that defines one of these is built by a loader somewhere,
    # possibly outside the texts. JSON builds only a class with json_create.
    HOOKS = %i[init_with encode_with marshal_load marshal_dump _load _dump revive yaml_initialize json_create].to_set.freeze #: Set[Symbol]

    # The names that count wherever a text spells them.
    WORDS = (PERMITS + UNSAFE + HOOKS + %i[unsafe_load_file load_stream parse_stream to_ruby yaml_tag]).freeze #: Set[Symbol]

    # The loads of YAML that build any class, each with the one of LOADS that
    # takes the same text and builds no class it is not given.
    SAFER = { load_stream: :safe_load_stream, unsafe_load: :safe_load, unsafe_load_file: :safe_load_file }.freeze #: Hash[Symbol, Symbol]

    # safe_load_stream is newer than the other two: Ruby 3.4 comes without it.
    SINCE = { safe_load_stream: " (Psych 5.2.5 or later, which Ruby 4.0 has)" }.freeze #: Hash[Symbol, String]

    # A tag of a YAML text that names a class. Rails reads the configuration
    # files of the app with a loader that builds any class.
    TAG = %r{!ruby/(?!sym|regexp|range)|tag:ruby\.yaml\.org} #: Regexp

    # @rbs @owned: Set[String?]
    # @rbs @quiet: Set[Prism::Node]

    # The last segment of each constant a tree defines or writes, with nil for
    # one it does not spell: a permitted class of such a name may be the app's.
    #: (Prism::Node) -> Set[String?]
    def self.owned(tree)
      found = Set.new #: Set[String?]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode, Prism::ModuleNode then found << node.constant_path.slice.split("::").last
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          found << node.name&.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          found << node.target.name&.to_s
        when Prism::CallNode then found << constant_set(node) if node.name == :const_set
        when Prism::SymbolNode, Prism::StringNode then found << nil if node.unescaped == "const_set"
        end
      end
      found
    end

    #: (Prism::CallNode) -> String?
    def self.constant_set(call)
      name = call.arguments&.arguments&.first
      name.unescaped if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)
    end

    # What to write where a load of YAML may build any class, by its place,
    # "lib/box.rb:3": the texts by path in. Only a line with nothing else on
    # it that lets a loader build one is here, and only a call that load?
    # would take under the other name. Marshal has no such load: its data has
    # to be written in another form first.
    #: (Hash[String, String]) -> Hash[String, String]
    def self.safer(texts)
      found = {} #: Hash[String, String]
      texts.sort.each do |path, text|
        next unless SAFER.each_key.any? { text.include?(_1.to_s) }

        result = Trees.parse(text)
        next unless result.success?

        loaders = new(Set[nil])
        known = Set.new #: Set[Prism::Node]
        known.compare_by_identity
        lines = {} #: Hash[Integer, String?]
        nodes = [result.value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next if !loaders.builds?(node) || known.include?(node)

          line = node.location.start_line
          instead = node.is_a?(Prism::CallNode) ? instead_of(node) : nil
          known << node.receiver if instead && node.is_a?(Prism::CallNode) && node.receiver
          lines[line] = lines.key?(line) ? nil : instead
        end
        lines.each { |line, instead| found["#{path}:#{line}"] = instead if instead }
      end
      found
    end

    #: (Prism::CallNode) -> String?
    def self.instead_of(call)
      name = SAFER[call.name]
      return unless name && yaml?(call.receiver) && plain?(call)

      "#{call.receiver&.slice}.#{name}#{SINCE[name]} in place of #{call.name}"
    end

    # Whether the call is a load of YAML whose arguments the text spells. A
    # second positional argument was the list of permitted classes before
    # Psych 4, and a splat can hold the keyword that is the list now.
    #: (Prism::CallNode) -> bool
    def self.load?(call)
      LOADS.include?(call.name) && yaml?(call.receiver) && plain?(call)
    end

    # Whether the text spells what a load of YAML is told.
    #: (Prism::CallNode) -> bool
    def self.plain?(call)
      first, *rest = call.arguments&.arguments || []
      return false if first.nil? || first.is_a?(Prism::SplatNode) || first.is_a?(Prism::ForwardingArgumentsNode) || first.is_a?(Prism::KeywordHashNode)

      rest.all? do |argument|
        argument.is_a?(Prism::KeywordHashNode) && argument.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
      end
    end

    #: (Prism::Node?) -> bool
    def self.yaml?(node)
      (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && YAMLS.include?(node.slice.delete_prefix("::"))
    end

    # The first line of a tree where an object of a class of the app may come
    # to hold variables that no text names: a load of data that builds any
    # class, or an instance_variable_set of a computed name.
    # @rbs tree: Prism::Node
    # @rbs owned: Set[String?]
    #: (Prism::Node, Set[String?]) -> Integer?
    def self.unnamed(tree, owned)
      loaders = new(owned)
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        return node.location.start_line if loaders.builds?(node) || computed?(node)
      end
      nil
    end

    SETTER = "instance_variable_set" #: String

    # A text with none of these words fills no object so.
    MENTION = Regexp.union([SETTER, *REVIVERS, *YAMLS, *WORDS.map(&:to_s)]) #: Regexp

    # A name that the text spells is read where it stands, and the setter as
    # a value may be sent with any name.
    #: (Prism::Node) -> bool
    def self.computed?(node)
      return node.unescaped == SETTER if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
      return false unless node.is_a?(Prism::CallNode) && node.name.to_s == SETTER

      name = node.arguments&.arguments&.first
      !(name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode))
    end

    # Whether the call writes data with Marshal, which builds no object. The
    # load that reads the data is another call.
    #: (Prism::CallNode) -> bool
    def self.dump?(call)
      on = call.receiver
      call.name == :dump && (on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)) && on.slice.delete_prefix("::") == "Marshal"
    end

    # owned holds what Loaders.owned gives for all of the app's texts.
    #: (Set[String?]) -> void
    def initialize(owned)
      @owned = owned
      quiet = Set.new #: Set[Prism::Node]
      @quiet = quiet.compare_by_identity
    end

    # Whether the node lets a loader build an object of a class of the app. A
    # parent is asked before its children, since it says which of them are read.
    #: (Prism::Node) -> bool
    def builds?(node)
      case node
      when Prism::CallNode then called?(node)
      when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then told?(node.read_name, node.value)
      when Prism::AssocNode
        key = node.key
        name = Literal.symbol(key.unescaped) if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
        return false unless name && (PERMITS.include?(name) || UNSAFE.include?(name))

        @quiet << key
        told?(name, node.value)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        name = node.name.to_s
        !@quiet.include?(node) && (REVIVERS.include?(name) || YAMLS.include?(name))
      when Prism::SymbolNode, Prism::StringNode
        text = node.unescaped.delete_suffix("=")
        !@quiet.include?(node) && (REVIVERS.include?(text) || YAMLS.include?(text) || WORDS.include?(Literal.symbol(text)))
      else false
      end
    end

    private

    #: (Prism::CallNode) -> bool
    def called?(node)
      receiver = node.receiver
      if receiver && (Loaders.load?(node) || (DUMPS.include?(node.name) && Loaders.yaml?(receiver)) || Loaders.dump?(node))
        @quiet << receiver
        return false
      end
      return told?(node.name.to_s.delete_suffix("=").to_sym, node.arguments&.arguments&.first) if node.attribute_write?

      WORDS.include?(node.name)
    end

    # Whether an option set to the value lets YAML build a class of the app.
    #: (Symbol, Prism::Node?) -> bool
    def told?(name, value)
      return !value.is_a?(Prism::FalseNode) if UNSAFE.include?(name)
      return false unless PERMITS.include?(name)

      !value.is_a?(Prism::ArrayNode) || !value.elements.all? do
        (_1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode)) && !@owned.include?(nil) && !@owned.include?(_1.name.to_s)
      end
    end
  end
end
