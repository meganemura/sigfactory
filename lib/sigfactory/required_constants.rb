# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"
require_relative "specs"

module Sigfactory
  # The constants a file gets by its own `require`. A Gemfile can keep a gem
  # out of the boot (`require: false`), and a file such as db/seeds.rb then
  # requires it itself: the booted app does not hold the constant, and the
  # file does. So a constant the checker cannot find is no finding below a
  # require, at the top of the same file, that brings it.
  #
  # The constant is not declared for the project, because app/ does not
  # require it, and the same name there fails when it runs. Which constants
  # a require brings is what Reflect saw in a process of its own
  # (`Facts#required_constants`).
  #
  # The require shows the constant when it returns. Code that runs after it
  # can take the constant away, hide it, or give its name to something else,
  # and does so by writing the constant's name as a symbol or a string, or by
  # an assignment. So where a text of the app does either to a name of the
  # constant's path, the finding stays. It stays too where the app may answer
  # `require` itself, or holds a file of the name that is required. Which code runs between the two lines is not followed:
  # any text of the app counts. Another file that calls a method by a name
  # it computes would keep every finding, and most apps have one, so there
  # the name has to be written, whole or as the two ends of it; in the file
  # itself any computed name counts.
  #
  # It is pure: the texts, the facts, and a diagnostic in. It knows Prism
  # and nothing of Steep or files.
  class RequiredConstants
    UNKNOWN = "Ruby::UnknownConstant" #: String

    # The methods that take a constant away, hide one, or set one by a name.
    CHANGES = %w[remove_const const_set private_constant].freeze #: Array[String]

    # The methods that call a method by a name, and the ones that run a
    # text. In the file itself, one whose name or text the file does not
    # give may do anything.
    SENDS = %w[send __send__ public_send method public_method singleton_method instance_method public_instance_method].freeze #: Array[String]
    EVALS = %w[eval instance_eval class_eval module_eval].freeze #: Array[String]

    # The methods that define one by a name, which may be `require`.
    DEFINES = %w[define_method define_singleton_method alias_method].freeze #: Array[String]

    # The method that brings the constants, and the global variables that
    # say which files it holds for loaded.
    REQUIRE = "require" #: String
    LOADED = %i[$" $LOADED_FEATURES].freeze #: Array[Symbol]

    # A text that may define `require`, or run a text that does: what is
    # left of it without the lines that only call it.
    REQUIRES = /^\s*require\s*\(?\s*(?:"[^"\n]*"|'[^'\n]*')\s*\)?\s*$/ #: Regexp
    MENTIONS = /\brequire\b(?!:)|\$"|LOADED_FEATURES/ #: Regexp

    # A string that names a constant alone.
    CONSTANT = /\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/ #: Regexp

    # A text with none of these holds none of the names above, however it
    # spells them: a string can write a letter as an escape.
    SPELLED = /remove_|const_|_const|private_|\\[xu0-7\n]/ #: Regexp

    # A piece of a string that ends or starts as one of CHANGES does.
    PIECE = /(?:\A|[\s.:(])(?:remove_?|const_|private_)\z|\A(?:_const|const|_set|_?constant)\b/ #: Regexp

    # The files a text requires by a literal name at its top, each with the
    # line of the first such require. A block or a condition around it may
    # not run, so one there is none.
    # @rbs text: String
    #: (String) -> Hash[String, Integer]
    def self.requires(text)
      return {} unless text.include?("require")

      program = Prism.parse(text).value
      found = {} #: Hash[String, Integer]
      program.statements.body.each do |statement|
        next unless statement.is_a?(Prism::CallNode)

        kind, feature = Specs.required(statement)
        found[feature] ||= statement.location.start_line if feature && kind == :require
      end
      found
    end

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @all: Hash[String, String]?
    # @rbs @files: Hash[String, [Hash[String, Integer], Hash[[Integer, Integer], String]]]
    # @rbs @changed: Set[String]?
    # @rbs @open: Hash[String, bool]

    # texts gives the text of every file of the app by its path from the
    # root, asked for only where a file has a constant to settle, and text
    # gives one.
    # @rbs facts: Facts
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &text: (String) -> String?
    #: (Facts, ^() -> Hash[String, String]) { (String) -> String? } -> void
    def initialize(facts, texts, &text)
      @facts = facts
      @texts = texts
      @text = text
      @files = {}
      @all = nil
      @changed = nil
      @open = {}
    end

    # Whether the diagnostic is of a constant that a require above it
    # brings.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def brought?(diagnostic)
      return false unless diagnostic.id == UNKNOWN

      requires, names = @files[diagnostic.path] ||= read(@text.call(diagnostic.path) || "")
      name = names[[diagnostic.line, diagnostic.column]] or return false
      brings = requires.any? do |feature, line|
        line < diagnostic.line && @facts.required_constants.fetch(feature, []).include?(name) && !held?(feature)
      end
      return false unless brings && !changed.include?(REQUIRE)

      !open?(diagnostic.path) && !name.split("::").any? { changed.include?(_1) || changed.include?(ANY) }
    end

    # What changed holds where a text changes a constant it does not name.
    ANY = "*" #: String

    private

    # Whether the app has a file of that name, which a load path can give in
    # place of the gem's.
    # @rbs feature: String
    #: (String) -> bool
    def held?(feature)
      file = feature.end_with?(".rb") ? feature : "#{feature}.rb"
      texts.each_key.any? { _1 == file || _1.end_with?("/#{file}") }
    end

    # The last name of each constant that a text of the app may take away,
    # hide, or set, and REQUIRE where one may answer that name.
    #: () -> Set[String]
    def changed
      @changed ||= begin
        found = Set.new #: Set[String]
        written = @facts.required_constants.values.flatten.flat_map { _1.split("::") }.uniq
        names = /\b(?:#{Regexp.union(written).source})\b/
        texts.each_value { |text| changes(Prism.parse(text).value, found) if SPELLED.match?(text) || names.match?(text) || MENTIONS.match?(text.gsub(REQUIRES, "")) }
        found
      end
    end

    #: () -> Hash[String, String]
    def texts = @all ||= @texts.call

    # Each place of a text that may change a constant: an assignment, the
    # name of the constant as a symbol or a string, a call that changes one
    # it does not name, or any other mention of such a call. And each that
    # may change what `require` does.
    # @rbs node: Prism::Node
    # @rbs found: Set[String]
    #: (Prism::Node, Set[String]) -> void
    def changes(node, found)
      case node
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        found << node.name.to_s
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        found << node.target.name.to_s
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        by_name = SENDS.include?(node.name.to_s) && CHANGES.include?(literal(given.first))
        if by_name || CHANGES.include?(node.name.to_s)
          found << (literal(given[by_name ? 1 : 0]) || ANY)
          # The name of the method is read here, and the rest below.
          rest = [node.receiver, *(by_name ? given.drop(1) : given), node.block].compact
          return rest.each { changes(_1, found) }
        end
      when Prism::DefNode
        found << REQUIRE if node.name.to_s == REQUIRE
      when Prism::AliasMethodNode
        found << ANY if CHANGES.any? { node.slice.include?(_1) }
        found << REQUIRE if node.slice.match?(/\b#{REQUIRE}\b/)
      when Prism::GlobalVariableReadNode, Prism::GlobalVariableWriteNode
        found << REQUIRE if LOADED.include?(node.name)
      when Prism::AssocNode
        # The key of `require: false`, as a Gemfile writes it, names no method.
        return changes(node.value, found) if literal(node.key) == REQUIRE
      when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode
        said(node.unescaped.scrub, found)
      end
      node.compact_child_nodes.each { changes(_1, found) }
    end

    # What a symbol or a string of the app says: a name, or a text to run.
    # @rbs text: String
    # @rbs found: Set[String]
    #: (String, Set[String]) -> void
    def said(text, found)
      found << ANY if CHANGES.any? { text.include?(_1) } || PIECE.match?(text)
      found << text.split("::").last.to_s if CONSTANT.match?(text)
      found << REQUIRE if text == REQUIRE || text.match?(/\b(?:def|alias|define_method|define_singleton_method|alias_method)\b.*\b#{REQUIRE}\b/)
    end

    # Whether the file calls or defines a method by a name it does not give,
    # or runs a text it does not give.
    # @rbs path: String
    #: (String) -> bool
    def open?(path)
      return @open.fetch(path) if @open.key?(path)

      @open[path] = unsaid?(Prism.parse(@text.call(path) || "").value)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def unsaid?(node)
      case node
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        name = node.name.to_s
        return true if (SENDS + DEFINES).include?(name) && literal(given.first).nil?
        return true if EVALS.include?(name) && (given.any? || node.block.is_a?(Prism::BlockArgumentNode))
        # A send by a literal name calls that method.
        return true if SENDS.include?(name) && (SENDS + EVALS).include?(literal(given.first))
      when Prism::SymbolNode, Prism::StringNode
        return true if (SENDS + EVALS).include?(node.unescaped)
      when Prism::AliasMethodNode
        return true if (SENDS + EVALS).any? { node.slice.split(/[\s:]+/).include?(_1) }
      end
      node.compact_child_nodes.any? { unsaid?(_1) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def literal(node)
      node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    end

    # @rbs text: String
    #: (String) -> [Hash[String, Integer], Hash[[Integer, Integer], String]]
    def read(text)
      requires = RequiredConstants.requires(text)
      names = {} #: Hash[[Integer, Integer], String]
      written(Prism.parse(text).value, names) unless requires.empty?
      [requires, names]
    end

    # Each constant a text names, whole and as written, by where it starts
    # and by where each further name of its path stands: the checker points
    # at the first name it cannot find. In the body of a class or a module a
    # name may be one of that body, or of what the class descends from, so
    # there only one written from the root, `::Faker`, is known.
    # @rbs node: Prism::Node
    # @rbs names: Hash[[Integer, Integer], String]
    # @rbs nested: bool
    #: (Prism::Node, Hash[[Integer, Integer], String], ?bool) -> void
    def written(node, names, nested = false)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        path = node.slice
        return node.compact_child_nodes.each { written(_1, names, nested) } if path.match?(/[^\w:]/)
        return if nested && !path.start_with?("::")

        places(node).each { names[[_1.start_line, _1.start_character_column]] = path.delete_prefix("::") }
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        node.compact_child_nodes.each { written(_1, names, true) }
      else
        node.compact_child_nodes.each { written(_1, names, nested) }
      end
    end

    # Where each name of a constant's path stands.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Location]
    def places(node)
      return [node.location, node.name_loc, *places(node.parent)] if node.is_a?(Prism::ConstantPathNode)

      node ? [node.location] : []
    end
  end
end
