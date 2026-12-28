# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "computed_names"
require_relative "folds"
require_relative "given_names"
require_relative "../literal"
require_relative "loaded_files"
require_relative "../redefined"
require_relative "../trees"

module Sigfactory
  # Which of the app's private methods and initializes a file that the
  # checker does not read may call: an initializer, a Rake task, a script,
  # or a template whose Ruby is not known. Such a call hands a parameter a
  # value that no call the checker answered with shows. It is pure: the
  # texts of those files in, the reason a method stays open out. It knows
  # Prism and no checker, no file, and no Rails.
  #
  # A text cannot say what a receiver is, so the name alone counts. A text
  # that calls a private method spells its name, whatever way it takes, and
  # one that builds an object spells its class. Where a call takes the name
  # or the class from a value, the text spells neither, and every method
  # that the call may reach stays open.
  #
  # Ruby runs a private method for a call on self alone, so of a file that is
  # surely Ruby only the names count that its tree calls so, or gives as a
  # symbol, in a string, or in a def: `SecureRandom.token(4)` and a comment
  # call no private `token`. A class is one that the text may build where a
  # constant or a string names it, but not where it is only the way to a
  # constant in it (`Provider::DEFAULTS.to_json`), nor in a string that holds
  # neither its name alone nor Ruby.
  class Elsewhere
    # A word that may name a method, a class, or a module.
    WORD = /#{Literal::WORD}[?!]?/ #: Regexp

    # The calls that take the name of a method from a value, and the ones
    # among them that reach a public method alone, as `new` is.
    PUBLIC = %i[public_send public_method public_instance_method try try!].to_set.freeze #: Set[Symbol]
    NAMED = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, *PUBLIC, :define_method, :alias_method].to_set.freeze #: Set[Symbol]

    # The calls above, and the ones that run a string as code. One of them
    # handed on as a name takes its own name from the arguments after it.
    HANDED = (NAMED + ClosedWorld::STRING_EVALS + Folds::NAMES + [:to_proc]).freeze #: Set[Symbol]

    # The methods that take a name, code, or a block to run, or that make an
    # object, so that what they run shows in no name alone: the ones above,
    # and each that Ruby defines for a class or for every object. A question
    # runs nothing, and neither do the ones that only read the object.
    TAKES = (HANDED + ComputedNames::DELEGATORS + GivenNames::RUBYS.reject { _1.end_with?("?") } -
             %i[to_s inspect name hash class object_id itself freeze dup clone == != ! === =~ !~ <=> < > <= >=]).freeze #: Set[Symbol]

    # Code in a template, and the forms above in a text that Prism does not
    # parse: a call that takes a name or a string as code, with an argument
    # that is no literal alone, one of these calls handed on as a name, and
    # a `new` on what is no constant.
    TAG = /<%(.*?)%>/m #: Regexp
    ALONE = /(?=\s*(?:[,)\]};\n]|\z|(?:do|if|unless|and|or)\b))/ #: Regexp
    VALUE = /(?![\w:=?!])(?>\s*\(?\s*)(?!\)|\z|\{|do\b|(?::[a-z_]\w*[?!]?|"[\w?!]*"|'[\w?!]*')#{ALONE})/ #: Regexp
    SENT = /(?<![\w:"'-])(?:#{Regexp.union([*(HANDED - Folds::NAMES - [:to_proc])].map(&:to_s).sort_by { -_1.size })})#{VALUE}|(?<![\w:]):["']?(?:#{Regexp.union((HANDED - %i[method]).map(&:to_s).sort_by { -_1.size })})(?![\w?!:])|\(\s*["':]+(?:method|#{Regexp.union((HANDED - %i[method]).map(&:to_s))})\b/ #: Regexp
    BUILT = /(?:[)\]}?!]|(?<![\w:])[a-z_@$][\w@]*)\s*(?:&?\.|::)\s*new\b|&\s*:new\b|\(\s*:new\b/ #: Regexp

    # @rbs @words: Hash[String, String]
    # @rbs @called: Hash[String, String]
    # @rbs @classes: Hash[String, String]
    # @rbs @published: bool
    # @rbs @known: Hash[String, Hash[Integer, Array[String]]]
    # @rbs @private_calls: Hash[Integer?, String]
    # @rbs @public_calls: String?
    # @rbs @ends: Array[[[String, String], Built?, String]]
    # @rbs @builds: Array[[Built?, String]]
    # @rbs @own_new: bool
    # @rbs @ways: Set[Prism::Node]
    # @rbs @renamed: Set[String]?

    # A text that may define `new`.
    OWN_NEW = /\bdef\b[^\n;]*\bnew\b|\b(?:define_method|define_singleton_method|alias|alias_method)\b[^\n]*\bnew\b/ #: Regexp

    # A text that may write a constant, and a `new` on one.
    WRITES = /[A-Z]\w*\s*(?:[,)=]|\|\||&&)|=>[ \t]*[\w:]*[A-Z]|\bfor\b|\bconst_(?:set|missing)\b|\bstub_const\b/ #: Regexp
    CONSTANT_BUILT = /([A-Z]\w*)\s*(?:&?\.|::)\s*new\b/ #: Regexp

    # What a `new` on a value passes: the plain arguments and the keywords.
    Built = Data.define(
      :count, #: Integer
      :keywords #: Array[String]
    )

    # settled holds the names that a computed send can take, by the path and
    # the offset of the read that gives it one (SettledSends).
    # @rbs texts: Hash[String, String]
    # @rbs settled: Hash[String, Hash[Integer, Array[String]]]
    # @rbs own_new: bool -- whether code of the app may define a `new`, which hands initialize what it likes
    # @rbs renamed: Set[String]? -- the constants that may hold a class of another name (Elsewhere.renamed)
    #: (Hash[String, String], ?settled: Hash[String, Hash[Integer, Array[String]]], ?own_new: bool, ?renamed: Set[String]?) -> void
    def initialize(texts, settled: {}, own_new: false, renamed: Elsewhere.renamed(texts))
      @renamed = renamed
      @words = {} #: Hash[String, String]
      @called = {} #: Hash[String, String]
      @classes = {} #: Hash[String, String]
      # The constants read so far as no more than the way to another.
      @ways = Set.new.compare_by_identity #: Set[Prism::Node]
      @builds = [] #: Array[[Built?, String]]
      @own_new = own_new || texts.any? { |path, text| Elsewhere.own_new?(path, text) }
      @published = false
      # The first call by a value that may reach a private method, by how many
      # arguments it passes, nil where the text does not say.
      @private_calls = {} #: Hash[Integer?, String]
      # The names of which the text gives only the ends, each with what the
      # call passes and its place.
      @ends = [] #: Array[[[String, String], Built?, String]]
      texts.each do |path, text|
        text.scan(WORD) { |word| @words[word.to_s] ||= path }
        trees = Elsewhere.trees(path, text)
        if trees.empty? || !Elsewhere.ruby?(path, text)
          text.scan(WORD) { |word| [@called, @classes].each { _1[word.to_s] ||= path } }
        end
        next if LoadedFiles.foreign?(text)

        known = GivenNames.names_in(path, text).merge(settled[path] || Hash.new)
        trees.empty? ? skim(path, text) : trees.each { read(path, _1, known) }
      end
    end

    # The text before and after what a name puts in it, as `["", "?"]` for
    # `"#{setting}?"`: whatever the rest gives, only a method whose name
    # starts and ends so can run. nil where the name has no such text, or
    # where it may be a method that takes the name of another, or code.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> [String, String]?
    def self.ends(node)
      node = node.receiver || node if node.is_a?(Prism::CallNode) && node.name == :to_sym && node.arguments.nil?
      return unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

      head, tail = [node.parts.first, node.parts.last].map { _1.is_a?(Prism::StringNode) ? _1.unescaped : "" }
      return if head.nil? || tail.nil? || head.empty? && tail.empty? || !head.valid_encoding? || !tail.valid_encoding?

      [head, tail] unless TAKES.any? { |name| ends?([head, tail], name.to_s) }
    end

    # The names that Rails joins for a method of a callback object: the kind
    # and the name of the callback, in the order that its `scope:` gives.
    # `define_callbacks` writes the name into the middle of a def's, so none
    # ends in `?` or `!`.
    CALLBACK = /(?:\A|_)(?:before|after|around)(?:\z|_(?!.*[?!]\z))/ #: Regexp

    # The macros of Active Model that say what stands around `attribute` in
    # the name of the method that answers for each attribute.
    AFFIXES = %w[attribute_method_prefix attribute_method_suffix attribute_method_affix].freeze #: Array[String]

    # The macro whose writer hands `build_keeper` the attributes of a keeper,
    # and the finder that hands `authenticate_pin` what a pin is checked with.
    NESTED = "accepts_nested_attributes_for" #: String
    SECRET = "authenticate_by" #: String

    # The words that a text must hold for a library to join some names.
    JOINERS = [*AFFIXES, NESTED, SECRET].freeze #: Array[String]

    # The ways a library may join a name, so that no text holds it: a writer
    # (`send("#{name}=", value)`, as Rails does for the parts of a date and for
    # a token), a method of a callback object, a method of a route's name,
    # which `link_to order` calls with the order, Devise's
    # `authenticate_admin!`, and, where a text holds the word, one that NESTED
    # or SECRET runs or that a prefix or a suffix makes of `attribute`. The
    # first three pass one value.
    # @rbs name: String
    #: (String) -> Array[Symbol]
    def self.joined(name)
      { writer: /\A\w+=\z/, callback: CALLBACK, route: /_(?:path|url)\z/, guard: /\Aauthenticate_\w+!\z/, nested: /\Abuild_\w+\z/, secret: /\Aauthenticate_\w+\z/, affix: /attribute/ }.filter_map { |how, form| how if name.match?(form) }
    end

    # The keys under which a macro of Rails takes the name of a method that it
    # calls with an argument: `rescue_from Lost, with: name`,
    # `validates :title, with: name`, `has_many :rows, before_add: name`,
    # `accepts_nested_attributes_for :rows, reject_if: name`. A callback takes
    # its name in its place, but Rails gives that method no argument.
    HANDLERS = %w[with before_add after_add before_remove after_remove reject_if constructor converter].freeze #: Array[String]

    # The calls that take no name under `with:`: Capybara's take the text of
    # a field, and Rails' `validates_format_of` raises for anything but a
    # pattern or a callable.
    FIELDS = %i[validates_format_of fill_in fill_in_rich_text_area has_field? has_no_field? have_field assert_field assert_no_field find_field].freeze #: Array[Symbol]

    # The places where a text puts a value that it computes under one of these
    # keys. Any hash counts, since it may be a macro's options later, and so
    # does any call, since it may hand them on. `proc { }` straight in the body
    # of a class is no name where no text gives a class another `proc`.
    # @rbs tree: Prism::Node
    #: (Prism::Node, ?entities: Set[String]) -> Array[Prism::Node]
    def self.handlers(tree, entities: Set.new)
      found = [] #: Array[Prism::Node]
      representations = Set.new #: Set[Prism::Node]
      procs = GivenNames.known.procs ? Elsewhere.procs(tree) : [] #: Array[Prism::Node]
      nodes = [[tree, false]] #: Array[[Prism::Node, bool]]
      nodes.each do |node, text|
        inside = case node
                 when Prism::KeywordHashNode, Prism::HashNode, Prism::ArgumentsNode then text
                 when Prism::CallNode
                   found << node if %i[[]= store].include?(node.name) && node.arguments&.arguments&.then { |given| given.size == 2 && handler?(given.fetch(0)) && names?(given.fetch(1)) }
                   # Grape passes the object to the entity class. The class
                   # under with: is not a selector for a callback.
                   if node.name == :present && node.receiver.nil? && !entities.empty? && (options = node.arguments&.arguments&.last).is_a?(Prism::KeywordHashNode)
                     options.elements.each do |pair|
                       next unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped == "with"

                       value = pair.value
                       representations << pair if value.is_a?(Prism::ConstantReadNode) && entities.include?(value.name.to_s)
                     end
                   end
                   FIELDS.include?(node.name)
                 when Prism::AssocNode
                   found << node if !text && !representations.include?(node) && handler?(node.key) && names?(node.value) && procs.none? { _1.equal?(node.value) }
                   # `format: { with: PATTERN }` holds a pattern.
                   node.key.is_a?(Prism::SymbolNode) && (_ = node.key).unescaped == "format"
                 else false
                 end #: bool
        node.compact_child_nodes.each { nodes << [_1, inside] }
      end
      found
    end

    # Each `proc { }` and `lambda { }` that the body of a class or a module
    # runs itself, so on the class. In a def or a block self may be any object,
    # whose class may have a method of the name.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.procs(tree)
      found = [] #: Array[Prism::Node]
      nodes = [[tree, false]] #: Array[[Prism::Node, bool]]
      nodes.each do |node, body|
        found << node if body && node.is_a?(Prism::CallNode) && PROCS.include?(node.name) && node.receiver.nil? && node.arguments.nil? && node.block.is_a?(Prism::BlockNode)
        inside = case node
                 when Prism::ClassNode, Prism::ModuleNode then true
                 when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode, Prism::SingletonClassNode then false
                 else body
                 end #: bool
        node.compact_child_nodes.each { nodes << [_1, inside] }
      end
      found
    end

    # The last names of the classes whose bodies hold such a call, and of what
    # each is written below, "" for one that is no constant.
    #: (Prism::Node) -> Array[String]
    def self.classes_with_procs(tree)
      Trees.nodes(tree).flat_map do |node|
        next [] unless node.is_a?(Prism::ClassNode) && Trees.nodes(node).any? { _1.is_a?(Prism::CallNode) && PROCS.include?(_1.name) && _1.receiver.nil? }

        above = node.superclass
        found = [node.name.to_s]
        found << (above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode) ? above.name.to_s : "") if above
        found
      end
    end

    # The calls that make a callable of their block.
    PROCS = %i[proc lambda].freeze #: Array[Symbol]

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.handler?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && HANDLERS.include?(node.unescaped)
    private_class_method :handler?

    # Whether a value may be the name of a method that the text does not say.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.names?(node)
      [Prism::SymbolNode, Prism::StringNode, Prism::LambdaNode, Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode,
       Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::IntegerNode, Prism::FloatNode].none? { node.is_a?(_1) }
    end
    private_class_method :names?

    # How many arguments a send hands the method it names, nil where the
    # text does not say.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Integer?
    def self.passes(node)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      return nil if !ClosedWorld::SENDS.include?(node.name) || given.empty?
      return nil if given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      given.size - 1
    end

    # Whether a name starts and ends so.
    # @rbs ends: [String, String]
    # @rbs name: String
    #: ([String, String], String) -> bool
    def self.ends?(ends, name) = name.size >= ends.sum(&:size) && name.start_with?(ends.fetch(0)) && name.end_with?(ends.fetch(1))

    # The constants that the texts write with a value that may be a class, by
    # their last names, since `Default = Page` lets `Default.new` build a
    # Page. nil where a text may write a constant of any name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.renamed(texts)
      found = Set.new #: Set[String]
      texts.each do |path, text|
        next unless text.scrub.match?(WRITES)

        left = trees(path, text)
        while (node = left.pop)
          left.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode then found << node.name.to_s unless classless?(node.value)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode then found << node.target.name.to_s unless classless?(node.value)
          when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found << node.name.to_s
          when Prism::DefNode then return if node.name == :const_missing
          when Prism::SymbolNode, Prism::StringNode then return if node.unescaped.scrub.match?(/\bconst_(?:set|missing)\b/)
          when Prism::CallNode
            next unless %i[const_set stub_const].include?(node.name)

            # Active Support's stub_const takes the module first.
            first, second = node.arguments&.arguments
            name = node.name == :stub_const && !first.is_a?(Prism::StringNode) ? second : first
            return unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

            found << name.unescaped
          end
        end
      end
      found
    end

    # Whether a literal shows that the value is no class, which a call on one,
    # as `%w[a].freeze`, does not change.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.classless?(node)
      case node
      when Prism::ArrayNode, Prism::HashNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::RegularExpressionNode,
           Prism::IntegerNode, Prism::FloatNode, Prism::RangeNode, Prism::LambdaNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then true
      when Prism::CallNode then node.name == :freeze && node.receiver.then { !_1.nil? && classless?(_1) }
      else false
      end
    end
    private_class_method :classless?

    # Whether the text may give a class a `new` of its own, which can hand
    # initialize other arguments than it takes. A def right in a class is a
    # method of its objects, as the action of a controller is.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def self.own_new?(path, text)
      return false unless text.scrub.match?(OWN_NEW)

      trees = trees(path, text)
      trees.empty? ? !LoadedFiles.foreign?(text) : trees.any? { makes_new?(_1, false) }
    end

    # @rbs node: Prism::Node
    # @rbs plain: bool -- whether a def here is a method of a class's objects
    #: (Prism::Node, bool) -> bool
    def self.makes_new?(node, plain)
      case node
      when Prism::ClassNode then plain = true
      when Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then plain = false
      when Prism::DefNode then return true if node.name == :new && !(plain && node.receiver.nil?)
      when Prism::AliasMethodNode then return true if node.new_name.then { _1.is_a?(Prism::SymbolNode) && _1.unescaped == "new" }
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        return true if %i[define_method define_singleton_method alias_method].include?(node.name) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped == "new"
      end
      node.compact_child_nodes.any? { makes_new?(_1, plain) }
    end
    private_class_method :makes_new?

    # What Ruby reads in a file: the text as it stands, as the Ruby of a
    # compiled template does, and the tags of a text that holds some. A text
    # that both ways can be read may be either. None where neither can.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[Prism::Node]
    def self.trees(path, text)
      return [] if LoadedFiles.foreign?(text)

      read = [text] #: Array[String]
      read << ruby_of(text) if text.include?("<%")
      read.map { Trees.of(_1) }.select(&:success?).map(&:value)
    end

    # The files whose name or first line says that they hold Ruby. A template
    # of another language can parse as Ruby too, with its calls in what Ruby
    # takes for comments, and one line of ERB can start with a sign alone.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def self.ruby?(path, text)
      return !text.match?(/^\s*%/) if path.end_with?(".erb")

      path.end_with?(".rb", ".rake", ".ru", ".gemspec", ".jbuilder") || %w[Rakefile Gemfile].include?(File.basename(path)) || text.match?(/\A#!.*\bruby\b/)
    end

    # The Ruby of an ERB template, with each tag on its own line, as the body
    # of a method, since a layout yields. What stands between the tags is text
    # of the page.
    # @rbs text: String
    #: (String) -> String
    def self.ruby_of(text)
      at = 0
      code = +"def page;"
      text.scan(/<%(%|#|=|-)?(.*?)-?%>/m) do
        found = Regexp.last_match #: MatchData
        code << "\n" * found.pre_match[at..].to_s.count("\n") << ";"
        code << (%w[% #].include?(found[1].to_s) ? "\n" * found[2].to_s.count("\n") : found[2].to_s) << ";"
        at = found.end(0).to_i
      end
      code << "\nend"
    end

    # Why a file the checker does not read may call the method, nil when
    # none may. built says that the method is an initialize, and names holds
    # the classes and modules whose objects run it.
    # @rbs name: String
    # @rbs names: Array[String]
    # @rbs built: bool
    # The block says whether a call with so many arguments, or a new that
    # passes what it is given, can run it.
    # @rbs spelled: bool -- whether a call by a computed name is taken not to reach it
    #: (String, Array[String], built: bool, ?spelled: bool) ?{ (Integer | Built | nil) -> bool } -> String?
    def reason(name, names, built:, spelled: false)
      _, _, place = @ends.find do |ends, given, _|
        (built ? [name, "new"] : [name]).any? { Elsewhere.ends?(ends, _1) } && (given.nil? || (built && @own_new) || !block_given? || yield(given))
      end unless spelled
      return "#{place} takes the name of what it calls from a value, and the check does not read that file" if place

      if built
        named = names.filter_map { |type| type.split("::").last }.find { @classes.key?(_1) }
        return "#{@classes.fetch(named)} names #{named}, and the check does not read that file" if named

        _, place = @builds.find { |made, _| made.nil? || @own_new || !block_given? || yield(made) }
        place ||= @public_calls || @private_calls.values.first
        return place && "#{place} may build any class, and the check does not read that file"
      end
      # `self.price = 1` calls `price=`, and no word of it holds the sign.
      word = name.chomp("=")
      spelling = @published || spelled ? @words : @called
      return "#{spelling.fetch(word)} names it, and the check does not read that file" if spelling.key?(word)

      return nil if spelled

      _, place = @private_calls.find { |count, _| !block_given? || yield(count) }
      place && "#{place} takes the name of what it calls from a value, and the check does not read that file"
    end

    private

    # Known are the names that a local holds, where every caller shows them,
    # by the offset of its read.
    # @rbs path: String
    # @rbs root: Prism::Node
    # @rbs known: Hash[Integer, Array[String]]
    #: (String, Prism::Node, ?Hash[Integer, Array[String]]) -> void
    def read(path, root, known = {})
      # A block, a fold, an enumerator, or a second name that runs a method
      # by a name the text does not give.
      by_value = ComputedNames.new(Set.new, Set.new).places(root).first
      @private_calls[nil] ||= "#{path}:#{by_value.first.location.start_line}" if by_value
      ComputedNames.runs(root).each { |node, count| @private_calls[count] ||= "#{path}:#{node.location.start_line}" }
      handler = Elsewhere.handlers(root).first
      @private_calls[nil] ||= "#{path}:#{handler.location.start_line}" if handler
      left = [root] #: Array[Prism::Node]
      while (node = left.pop)
        left.concat(node.compact_child_nodes)
        place = "#{path}:#{node.location.start_line}"
        @builds << [built(node), place] if builds?(node)
        called(node) { @called[_1] ||= path }
        classes(node) { @classes[_1] ||= path }
        @published ||= publishes?(node)
        next unless node.is_a?(Prism::CallNode)

        arguments = node.arguments&.arguments || []
        first = arguments.first
        names = (known[first.location.start_offset] if first && GivenNames.read?(first))
        if names && names.none? { TAKES.include?(Literal.symbol(_1)) }
          names.each { |name| [@words, @called, @classes].each { _1[name] ||= path } }
          next
        end
        ends = first && ClosedWorld::SENDS.include?(node.name) ? Elsewhere.ends(first) : nil
        if ends
          count = Elsewhere.passes(node)
          @ends << [ends, count && Built.new(count: count, keywords: []), place]
          next
        end
        case reach(node.name, arguments)
        when :private then @private_calls[first && spelt(first) ? nil : Elsewhere.passes(node)] ||= place
        when :public then @public_calls ||= place
        end
        code = arguments.first
        read(path, Trees.parse(code.unescaped).value) if ClosedWorld::STRING_EVALS.include?(node.name) && code.is_a?(Prism::StringNode)
      end
    end

    # The names by which a node may call a private method: the one of a call
    # on self, and each that a def, a symbol, or a string spells.
    # @rbs node: Prism::Node
    #: (Prism::Node) { (String) -> void } -> void
    def called(node)
      case node
      when Prism::CallNode then yield node.name.to_s.chomp("=") if node.receiver.nil? || own?(node.receiver)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then yield node.read_name.to_s
      when Prism::CallTargetNode, Prism::DefNode then yield node.name.to_s.chomp("=")
      # A command line may run Ruby, as `system "bin/rails runner ..."` does.
      when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode then node.unescaped.scrub.scan(WORD) { yield _1.to_s }
      end
    end

    # The names of the classes that a node may hand on or build: each
    # constant, but not one that only leads to another that is asked for
    # something at once, and what a symbol or a string says. A string says a
    # class by its path alone or as code, and a part of one may be a part of
    # either.
    # @rbs node: Prism::Node
    #: (Prism::Node) { (String) -> void } -> void
    def classes(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode,
           Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
        yield node.name.to_s unless @ways.include?(node)
      when Prism::CallNode
        way = node.receiver
        if way.is_a?(Prism::ConstantPathNode) && node.name != :new
          @ways << way if (way = way.parent)
          @ways << way if way.is_a?(Prism::ConstantPathNode) && (way = way.parent)
        end
      when Prism::SymbolNode, Prism::XStringNode then node.unescaped.scrub.scan(WORD) { yield _1.to_s }
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode
        node.parts.each { |part| part.unescaped.scrub.scan(WORD) { yield _1.to_s } if part.is_a?(Prism::StringNode) }
      when Prism::StringNode
        text = node.unescaped.scrub
        text.scan(WORD) { yield _1.to_s } if text.match?(/[A-Z]/) && Prism.parse_success?(text)
      end
    end

    # Whether the receiver is self, in parentheses or not.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def own?(node)
      return true if node.is_a?(Prism::SelfNode)

      node.is_a?(Prism::ParenthesesNode) && (node.body.nil? || node.body.compact_child_nodes.any? { own?(_1) })
    end

    # The calls that say who may call a method.
    VISIBILITY = %i[private public protected private_class_method public_class_method module_function].freeze #: Array[Symbol]

    # Whether the node may make a method public whose name the text does not
    # give: a `public` of a value, or a `private` of the app's own, which may
    # do nothing. Any call of that name can then reach it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def publishes?(node)
      return VISIBILITY.include?(node.name) if node.is_a?(Prism::DefNode)
      return (_ = node.new_name).then { _1.is_a?(Prism::SymbolNode) && VISIBILITY.include?(spelt(_1)) } if node.is_a?(Prism::AliasMethodNode)
      return false unless node.is_a?(Prism::CallNode)

      # `send(:public, *names)` is a `public` too.
      called, given = Redefined.sent(node)
      return given.any? { VISIBILITY.include?(spelt(_1)) } unless %i[public protected].include?(called)

      given.any? { !(spelt(_1) || _1.is_a?(Prism::DefNode)) }
    end

    # Which methods the call may reach by a name, or code, that it takes
    # from a value the text does not spell: any one, a public one alone, or
    # none (nil). A string's own words are among the words of the text.
    # @rbs name: Symbol
    # @rbs arguments: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Symbol?
    def reach(name, arguments)
      return nil unless HANDED.include?(name)

      first, *rest = arguments
      # With no argument, instance_eval runs its block, and `method` is a
      # method of the app's or a local.
      return nil if first.nil?
      # ComputedNames reads a fold, but not one that another call runs.
      return (:private unless arguments.all? { spelt(_1) }) if name == :alias_method

      sent = spelt(first)
      if sent
        return nil if ClosedWorld::STRING_EVALS.include?(name) || !HANDED.include?(sent)
        # The object runs the call it names wherever it goes, and the block
        # of a symbol runs the method of any name.
        return :private if ClosedWorld::METHOD_OBJECTS.include?(name) || sent == :to_proc
        return reach(sent, rest) unless Folds::NAMES.include?(sent)

        return rest.all? { spelt(_1) } ? nil : :private
      end
      return nil if Folds::NAMES.include?(name) || name == :to_proc
      return :private if !PUBLIC.include?(name) || ClosedWorld::METHOD_OBJECTS.include?(name) || first.is_a?(Prism::SplatNode)

      # The name may be `send`, which then takes its own from the next one.
      rest.all? { spelt(_1) } ? :public : :private
    end

    # The name a symbol or a string spells, nil for another value.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def spelt(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? Literal.symbol(node.unescaped) : nil

    # Whether the node builds an object of a class that the text need not
    # spell: a new on what is no constant, or `new` handed on as a name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def builds?(node)
      case node
      when Prism::CallNode
        return true if HANDED.include?(node.name) && (node.arguments&.arguments || []).any? { spelt(_1) == :new }

        receiver = node.receiver
        return true if node.name == :to_proc && receiver && spelt(receiver) == :new

        node.name == :new && !receiver.nil? && !spelled?(receiver)
      when Prism::BlockArgumentNode then node.expression.then { _1.is_a?(Prism::SymbolNode) && _1.unescaped == "new" }
      # The class that the text makes is one that the caller does not know.
      when Prism::ClassNode then node.superclass.then { (_1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode)) && !spelled?(_1) }
      else false
      end
    end

    # What a `new` passes, nil where the text does not say, or where it is
    # handed on as a name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Built?
    def built(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :new

      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      last = given.last
      keys = last.is_a?(Prism::KeywordHashNode) ? last.elements : given.take(0)
      plain = last.is_a?(Prism::KeywordHashNode) ? given.take(given.size - 1) : given
      return if node.block.is_a?(Prism::BlockArgumentNode) || plain.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      names = keys.map { |each| (_ = each.key).unescaped if each.is_a?(Prism::AssocNode) && each.key.is_a?(Prism::SymbolNode) }
      Built.new(count: plain.size, keywords: names.compact) unless names.include?(nil)
    end

    # Whether the value is a class that the text spells: a constant
    # that no text gives another class, a choice
    # between constants, or a class made on the spot from constants, or from
    # the names of a struct's members.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def spelled?(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @renamed.then { |renamed| !renamed.nil? && !renamed.include?(node.name.to_s) }
      when Prism::ParenthesesNode then node.body.then { |body| body.is_a?(Prism::StatementsNode) && body.body.size == 1 && spelled?(body.body.first) }
      when Prism::IfNode
        [node, node.subsequent].all? do |branch|
          statements = branch.is_a?(Prism::IfNode) || branch.is_a?(Prism::ElseNode) ? branch.statements : nil
          !statements.nil? && statements.body.size == 1 && spelled?(statements.body.first)
        end
      when Prism::CallNode
        return true if struct?(node)

        node.block.nil? && %i[new include].include?(node.name) && (node.arguments&.arguments || []).all? { spelled?(_1) } &&
          node.receiver.then { |receiver| receiver.is_a?(Prism::ConstantReadNode) ? receiver.name == :Class : receiver.is_a?(Prism::CallNode) && spelled?(receiver) }
      else false
      end
    end

    # `Struct.new(:email, :name)`, whose objects run Struct's own initialize.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def struct?(node)
      owner = node.receiver
      ours = owner.is_a?(Prism::ConstantReadNode) || owner.is_a?(Prism::ConstantPathNode) && owner.parent.nil?
      ours && (_ = owner).name == :Struct && node.name == :new && node.block.nil? && (node.arguments&.arguments || []).all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::KeywordHashNode) }
    end

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> void
    def skim(path, text)
      code = text.include?("<%") ? text.scan(TAG).join("\n") : text
      @builds << [nil, path] if code.match?(BUILT) || code.scan(CONSTANT_BUILT).any? { |name,| @renamed.then { _1.nil? || _1.include?(name.to_s) } }
      @private_calls[nil] ||= path if code.match?(SENT)
    end
  end
end
