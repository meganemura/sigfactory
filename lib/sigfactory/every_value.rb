# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "every_answer"
require_relative "facts"
require_relative "rails/event_payloads"
require_relative "names/handed_names"
require_relative "names/kept_objects"
require_relative "names/literal_names"
require_relative "struct_names"
require_relative "outline"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # The names that every value of the app answers alike, as `x.nil?` gives
  # true or false whatever x is. The checkers leave a call on an untyped value
  # untyped, so in the rounds of body inference, and nowhere else, they are
  # told what such a call gives (Project#untyped_answers). `sigfactory check`
  # reports what it did before.
  #
  # The booted app says what every body in the process gives (EveryAnswer).
  # Here the app's texts say what the boot does not show: a definition that
  # runs later, a stub that spells the name, and an object of a library that
  # answers any name with what it builds (EveryAnswer::APART). Any doubt takes
  # the name away, and the call stays untyped.
  #
  # Pure: what the booted app says, the texts, the definitions in them, and
  # the templates in, names out. It knows Prism and nothing of Steep, files,
  # or the database.
  #
  # EveryAnswer reads the libraries' files that the process has not loaded
  # too, so what is left out of sight is a body that a library makes after the
  # boot under a name that no text spells: by a computed name, from a string,
  # or in a compiled file.
  class EveryValue
    # @rbs @answers: Hash[String, Facts::EveryAnswer]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @texts: Hash[String, String]
    # @rbs @ran: Set[String]
    # @rbs @templates: Array[Facts::Template]
    # @rbs @trees: Hash[String, Array[Prism::Node]]
    # @rbs @code: Hash[String, String]
    # @rbs @literal: LiteralNames
    # @rbs @open: String?
    # @rbs @handed: HandedNames?
    # @rbs @definers: Array[NameDefiners::Definer]
    # @rbs @opened: bool
    # @rbs @reasons: Hash[String, String?]?

    # The names that EveryAnswer reads the bodies of.
    NAMES = %w[! != equal? is_a? kind_of? instance_of? nil? present? blank? == eql?].freeze #: Array[String]

    # The label of a definition that only mixes a module in. The booted app
    # says what every module of the process gives, mixed in or not, and the
    # defs of a module that a text makes later are definitions of their own.
    MIXED = /\A(?:prepend|extend)\b/ #: Regexp

    # The calls that take a name and only call the method, each with the
    # place of the name among its arguments.
    CALLERS = {
      send: 0, public_send: 0, __send__: 0, try: 0, try!: 0, respond_to?: 0, assert_predicate: 1, refute_predicate: 1, assert_not_predicate: 1, assert_operator: 1, refute_operator: 1,
      assert_not_operator: 1
    }.freeze #: Hash[Symbol, Integer]

    # What makes a class of the app answer a name by method_missing.
    BARE = /\bBasicObject\b|\bundef(?:_method|ine_method)?\b|\bremove_method\b/ #: Regexp

    # How many arguments a plain call of each name passes.
    ARGUMENTS = EveryAnswer::NAMES #: Hash[String, Integer]

    # The constants and the calls by which a text may hold an object of the
    # library itself.
    HELD = {
      "Jbuilder" => /\bJbuilder/,
      "Builder" => /(?<![\w:])(?:::)?Builder::|\bXmlMarkup\b|\bXmlBase\b|\bBlankSlate\b|\bto_xml\b/,
      "ScoutApm" => /\bScoutApm\b(?!::Context\b)/,
      "XPath" => /\bXPath\b|\bCapybara::(?:Selector|Queries|RSpecMatchers)\b|\b(?:add|modify)_selector\b/,
      "Ractor" => /\bRactor\b/,
      "Molinillo" => /\bMolinillo\b/,
      "PubGrub" => /\bPubGrub\b/,
      "WebMock" => /\bNestedRSpecMatcher\b/,
      "YARD" => /\bYARD\b/,
      "Parslet" => /\bParslet\b/
    }.freeze #: Hash[String, Regexp]

    # The local that the compiled templates of each handler keep it in.
    BUILDERS = { "Jbuilder" => ["jbuilder", :json], "Builder" => ["builder", :xml] }.freeze #: Hash[String, [String, Symbol]]

    # The blocks that FactoryBot runs on its proxy, which it also yields.
    FACTORY_BLOCKS = %i[define modify factory trait transient].freeze #: Array[Symbol]

    # definitions are the ones of the texts that the boot did not run for
    # sure, and ran the paths that it loaded.
    # @rbs answers: Hash[String, Facts::EveryAnswer]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs texts: Hash[String, String]
    # @rbs ran: Set[String]
    # @rbs templates: Array[Facts::Template]
    # @rbs definers: Array[NameDefiners::Definer]
    #: (Hash[String, Facts::EveryAnswer], Array[Redefined::Definition], Hash[String, String], Set[String], Array[Facts::Template], Array[NameDefiners::Definer]) -> void
    def initialize(answers, definitions, texts, ran, templates, definers)
      @answers = answers
      @definitions = definitions.reject { _1.names.nil? && _1.label.match?(MIXED) }
      # What a template hands on counts as what a text does.
      @code = templates.filter_map { |template| (code = template.code) && ["#{template.path} ", code] }.to_h #: Hash[String, String]
      @texts = texts.merge(@code)
      @open = nil
      @opened = false
      @handed = nil
      @definers = definers
      @literal = LiteralNames.new(@texts)
      @ran = ran
      @templates = templates
      @trees = {} #: Hash[String, Array[Prism::Node]]
    end

    # The type of a call by each name, as Project#untyped_answers takes it.
    #: () -> Hash[String, String]
    def names = NAMES.reject { reasons[_1] }.to_h { [_1, @answers.fetch(_1).gives.to_s] }

    # Why each name is left out, nil for one that is not.
    #: () -> Hash[String, String?]
    def reasons = @reasons ||= NAMES.to_h { [_1, reason(_1)] }

    private

    # @rbs name: String
    #: (String) -> String?
    def reason(name)
      answer = @answers.fetch(name, nil) or return "the booted app does not say what answers it"
      return "of #{answer.held || "no body that gives a value"}" unless answer.gives

      bare = bare(answer.bare)
      return "of the class without Ruby's own methods in #{bare}" if bare

      asked = [name, *answer.leans]
      defined = @definitions.find { |each| defines?(each, asked) }
      return "of the definition at #{defined.path}:#{defined.line}" if defined

      handed = handed_names.places(asked).first
      return "#{handed} hands a name to a method that defines one" if handed

      path = @texts.keys.find { |each| tree(each).any? { gives?(_1, each, asked) } }
      return "#{path} may define one on self by a computed name" if path

      path = @texts.keys.find { spells?(_1, name) }
      return "#{path} spells it" if path

      path = @texts.keys.find { |each| answer.leans.any? { stubs?(each, _1) } }
      return "#{path} makes another #{answer.leans.find { stubs?(path, _1) }}" if path

      return "#{open} may give an OpenStruct names from data" if open

      path = @texts.keys.find { odd?(_1, name) }
      return "#{path} calls it with other arguments" if path

      answer.apart.each { |library| (place = apart(library)) && (return "of an object of #{library} in #{place}") }
      nil
    end

    # Whether a definition may give a value a body of one of the names: by the
    # name, by one that it computes and no text settles, or by a
    # method_missing of an object that has none of Ruby's own methods.
    # @rbs definition: Redefined::Definition
    # @rbs asked: Array[String]
    #: (Redefined::Definition, Array[String]) -> bool
    def defines?(definition, asked)
      return true if definition.names&.include?(EveryAnswer::MISSING)
      return !@literal.settled?(definition.path, definition.line, asked) if definition.names.nil?

      # `define_method(:"#{name}?")` makes any name of the form.
      return true if definition.names.any? { |each| each.is_a?(Regexp) && asked.any? { |name| each.match?(name) } }

      asked.any? { |name| ClosedWorld.gives_in_sight?(definition, name) { Outline.spelled_in(@texts.fetch(definition.path), [name]).to_set } }
    end

    #: () -> HandedNames
    def handed_names
      handed = @handed
      return handed if handed

      # A shell script or a file for another tool is no Ruby.
      trees = @texts.keys.select { Prism.parse_success?(@texts.fetch(_1)) }.to_h { [_1, tree(_1).fetch(0)] }
      @handed = HandedNames.new(trees, @ran, @code.keys.to_set, @definers)
    end

    # Whether a call on self runs a method by a name that no text settles with
    # what defines another, as `send(kind, name) { 3 }` does.
    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs asked: Array[String]
    #: (Prism::Node, String, Array[String]) -> bool
    def gives?(node, path, asked)
      return false unless node.is_a?(Prism::CallNode) && LiteralNames::SENDS.include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

      given = node.arguments&.arguments || []
      name = given.first or return false
      return false unless Outline.spelled(name).nil? && (given.size > 1 || name.is_a?(Prism::SplatNode) || name.is_a?(Prism::ForwardingArgumentsNode))

      !@literal.settled?(path, (node.message_loc || node.location).start_line, asked)
    end

    # The text that may make a class that answers names by method_missing:
    # one that takes Ruby's own methods away, or a class below one of the
    # process that has none. What stands outside the defs and the blocks of a
    # file that the boot loaded is in the process. names are the last parts of
    # the names of such classes.
    # @rbs names: Array[String]
    #: (Array[String]) -> String?
    def bare(names)
      above = /\b(?:#{names.map { Regexp.escape(_1) }.join("|")})\b/ if names.any?
      @texts.keys.find do |path|
        text = @texts.fetch(path)
        next false unless text.match?(BARE) || (above && text.match?(above))

        nodes = tree(path)
        nodes = nodes.select { later?(_1) }.flat_map { EveryValue.nodes(_1) } if @ran.include?(path)
        nodes.any? { bare?(_1, names) }
      end
    end

    # The text that may give an OpenStruct a name from data.
    #: () -> String?
    def open
      return @open if @opened

      @opened = true
      @open = StructNames.new(@texts.keys.to_h { [_1, tree(_1)] }).place
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def later?(node) = node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

    # @rbs node: Prism::Node
    # @rbs names: Array[String]
    #: (Prism::Node, Array[String]) -> bool
    def bare?(node, names)
      case node
      when Prism::UndefNode then takes?(node.names)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.name == :BasicObject
      # `undef:` is an option of String#encode, and no method has the name.
      when Prism::SymbolNode then node.unescaped != "undef" && node.unescaped.match?(BARE)
      when Prism::StringNode then node.unescaped.match?(BARE)
      when Prism::ClassNode then (above = node.superclass) ? names.include?(EveryValue.constant(above).to_s) : false
      when Prism::CallNode
        return takes?(node.arguments&.arguments || []) if node.name.to_s.match?(BARE)

        node.name == :new && !node.receiver.nil? && EveryValue.constant(node.receiver || node) == "Class" && (node.arguments&.arguments || []).any? { names.include?(EveryValue.constant(_1).to_s) }
      else false
      end
    end

    # Whether a call that takes the methods away may take one of the asked
    # names, without which a method_missing answers it.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def takes?(given)
      given.none? || given.any? { |each| (name = Outline.spelled(each)).nil? || NAMES.include?(name) }
    end

    # Whether a text calls the name with another number of arguments, so a
    # method that only bears the name may answer, or tells a mock to answer
    # a name that the text does not show.
    # @rbs path: String
    # @rbs name: String
    #: (String, String) -> bool
    def odd?(path, name)
      text = @texts.fetch(path)
      return false unless text.include?(name) || text.include?("Mock")

      tree(path).any? do |node|
        next false unless node.is_a?(Prism::CallNode)

        given = node.arguments&.arguments || []
        next given.none? || Outline.spelled(given.fetch(0)).nil? if node.name == :expect && node.receiver && text.include?("Mock")

        node.name.to_s == name && !node.receiver.nil? && (given.size != ARGUMENTS.fetch(name) || given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) })
      end
    end

    # Whether a text holds the name as a symbol, a string, or a label, other
    # than for a call of it.
    # @rbs path: String
    # @rbs name: String
    #: (String, String) -> bool
    def spells?(path, name)
      return false unless @texts.fetch(path).include?(name)

      nodes = tree(path)
      called = Set.new #: Set[Integer?]
      nodes.each do |node|
        case node
        when Prism::BlockArgumentNode then called << node.expression&.object_id
        # A definition, which defines? asks about.
        when Prism::AliasMethodNode then called.merge(node.compact_child_nodes.map(&:object_id))
        # The text between the values of a string with values in it.
        when Prism::InterpolatedStringNode then called.merge(node.parts.map(&:object_id))
        when Prism::CallNode
          place = CALLERS.fetch(node.name, nil)
          called << node.arguments&.arguments&.at(place)&.object_id if place
        end
      end
      nodes.any? { |node| (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == name && !called.include?(node.object_id) }
    end

    # The calls that give an object a method by a name they are handed. The
    # ones that define it, as `delegate`, are definitions already.
    GIVERS = /stub|receive|expect|double|\Aspy|mock/ #: Regexp

    # Whether a text hands the name to a call that gives an object a method.
    # The methods that a body stands on have names that an app writes for
    # other ends, as `with` in `validates :name, format: { with: /a/ }`.
    # @rbs path: String
    # @rbs name: String
    #: (String, String) -> bool
    def stubs?(path, name)
      text = @texts.fetch(path)
      return false unless text.include?(name) && text.match?(/stub|receive|expect|double|spy|mock/)

      tree(path).any? do |node|
        next false unless node.is_a?(Prism::CallNode) && node.name.match?(GIVERS)

        given = (node.arguments&.arguments || []).flat_map { |each| each.is_a?(Prism::KeywordHashNode) || each.is_a?(Prism::HashNode) ? each.elements.filter_map { |pair| pair.key if pair.is_a?(Prism::AssocNode) } : [each] }
        given.any? { Outline.spelled(_1) == name }
      end
    end

    # @rbs path: String
    #: (String) -> Array[Prism::Node]
    def tree(path) = @trees[path] ||= EveryValue.nodes(Trees.of(@texts.fetch(path)).value)

    # The place where an object of the library may be a value like any other,
    # nil where the texts show that it never is.
    # @rbs library: String
    #: (String) -> String?
    def apart(library)
      return factories if library == "FactoryBot"
      return @texts.keys.find { image?(_1) } if library == "Vips"
      return @texts.keys.find { transaction?(_1) || (@texts.fetch(_1).match?(NOTIFIED) && EventPayloads.transaction?(tree(_1))) } if library == "ActiveRecord::Transaction"
      return @texts.keys.find { expected?(_1) } if library == "RSpec::Mocks"
      return @texts.keys.find { matcher?(_1) } if library == "RSpec::Be"

      pattern = HELD[library] or return "a place that is not known"
      handler, local = BUILDERS[library]
      own = @templates.select { _1.handler == handler }.map { "#{_1.path} " }
      path = (@texts.keys - own).find { @texts.fetch(_1).match?(pattern) && code(_1).match?(pattern) }
      return path if path
      return if handler.nil? || local.nil?

      @templates.find { |template| template.handler == handler && ((code = template.code).nil? || !EveryValue.only_called?(code, local)) }&.path
    end

    # Whether a text may hold a transaction of Active Record's: the block of
    # `transaction` is given it, `current_transaction` returns it, and an
    # event's payload holds it. The name as a symbol or a string may call the
    # method, unless it names a strategy of DatabaseCleaner.
    # @rbs path: String
    #: (String) -> bool
    def transaction?(path)
      return false unless @texts.fetch(path).include?("transaction") || @texts.fetch(path).include?("Transaction")

      called = Set.new #: Set[Integer]
      strategies = tree(path).filter_map { |node| node.arguments&.arguments&.first&.object_id if node.is_a?(Prism::CallNode) && %i[strategy= clean_with].include?(node.name) }
      tree(path).any? do |node|
        next !strategies.include?(node.object_id) && %w[transaction current_transaction user_transaction].include?(node.unescaped) if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
        next @texts.fetch(path).include?("ActiveRecord") && %i[Transaction NullTransaction].include?(node.name) if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
        next false unless node.is_a?(Prism::CallNode)

        receiver = node.receiver
        called << receiver.object_id if receiver && %i[after_commit after_rollback].include?(node.name)
        next !called.include?(node.object_id) if %i[current_transaction user_transaction].include?(node.name)

        node.name.to_s.end_with?("transaction") && (node.block.is_a?(Prism::BlockArgumentNode) || ((block = node.block).is_a?(Prism::BlockNode) && !block.parameters.nil?))
      end
    end

    NOTHING = /(?!)/ #: Regexp
    NOTIFIED = /\bNotifications\b|\bSubscriber\b|LogSubscriber/ #: Regexp

    # Whether a text may hold what `allow_any_instance_of(...).to` gives,
    # which is one of RSpec's own proxies.
    # @rbs path: String
    #: (String) -> bool
    def expected?(path)
      text = @texts.fetch(path)
      return true if text.include?("FluentInterfaceProxy")
      return false unless text.include?("any_instance_of")

      nodes = tree(path)
      objects = KeptObjects.new(nodes, asked: NAMES, plain: NOTHING)
      nodes.any? { |node| node.is_a?(Prism::CallNode) && %i[allow_any_instance_of expect_any_instance_of].include?(node.name) && objects.kept?(node) }
    end

    # Whether a text may hold RSpec's matcher `be` with no value of its own,
    # whose `==` gives another matcher. `expect(size).to be > 3` and
    # `expect(line).to be` hand it to RSpec alone.
    # @rbs path: String
    #: (String) -> bool
    def matcher?(path)
      return false unless @texts.fetch(path).match?(/\b(?:be|a_value|BuiltIn)\b/)

      spent = Set.new.compare_by_identity #: Set[Prism::Node]
      tree(path).each do |node|
        next unless node.is_a?(Prism::CallNode) && (receiver = node.receiver)

        spent << receiver if %i[< <= > >= =~].include?(node.name)
        spent.merge(node.arguments&.arguments || []) if %i[to not_to to_not].include?(node.name) && receiver.is_a?(Prism::CallNode) && %i[expect is_expected].include?(receiver.name)
      end
      tree(path).any? do |node|
        case node
        when Prism::SymbolNode, Prism::StringNode then %w[be a_value].include?(node.unescaped)
        when Prism::ConstantReadNode, Prism::ConstantPathNode then node.name == :BuiltIn
        when Prism::CallNode then %i[be a_value].include?(node.name) && (node.arguments&.arguments || []).none? { !_1.is_a?(Prism::SplatNode) } && !spent.include?(node)
        else false
        end
      end
    end

    # The ways a text may be given an image with no name of its class, and
    # what an image gives that is none.
    PIPELINES = /\bImageProcessing|\bread_image\b|\bimage_processing\b/ #: Regexp
    PLAIN = /\A(?:width|height|bands|size|\w+_buffer|write_to_\w+|avg|min|max)\z/ #: Regexp

    # The calls that put one image into another.
    JOINS = /\A(?:insert|join|composite2?|bandjoin|merge|mosaic|add|subtract|multiply)\z/ #: Regexp

    # Whether a text may hold an image of Vips, which answers `!` and `!=`
    # with another image: it names the class or a way to one, unless each
    # image is only called and what a call gives is a number, a string, or
    # another such image.
    # @rbs path: String
    #: (String) -> bool
    def image?(path)
      text = @texts.fetch(path)
      return true if text.match?(PIPELINES) && code(path).match?(PIPELINES)

      text.include?("Vips") && EveryValue.holds_image?(text, tree(path))
    end

    # image? for one text that names the library, whatever else may hand an
    # image on.
    # @rbs text: String
    # @rbs nodes: Array[Prism::Node] -- every node of the text
    #: (String, ?Array[Prism::Node]) -> bool
    def self.holds_image?(text, nodes = EveryValue.nodes(Trees.of(text).value))
      objects = KeptObjects.new(nodes, asked: NAMES, plain: PLAIN, joins: JOINS, made: "Vips::Image")
      nodes.any? do |node|
        next true if (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)) && node.unescaped.match?(/\A(?:::)?Vips(?:::\w+)*\z/)
        next false unless EveryValue.constant(node) == "Vips"

        case above = objects.above(node)
        when Prism::StatementsNode then false
        when Prism::CallNode then !(above.receiver.equal?(node) && %i[block block_untrusted vips_foreign_find_load].include?(above.name))
        when Prism::ConstantPathNode then above.name != :Error && (above.name != :Image || objects.kept?(above))
        else true
        end
      end
    end

    # A text without the parts that hand no object on: the comments, what a
    # require or a line of the Gemfile loads, the title of a test, and a
    # class that gets a module of the app's which does not speak of self,
    # where self is an object of the class.
    # @rbs path: String
    #: (String) -> String
    def code(path)
      text = @texts.fetch(path).b
      result = Trees.of(@texts.fetch(path))
      return text unless result.success?

      gone = result.comments.map(&:location)
      tree(path).each do |node|
        next unless node.is_a?(Prism::CallNode)

        given = node.arguments&.arguments || []
        gone.concat(given.map(&:location)) if node.receiver.nil? && %i[gem require require_relative].include?(node.name)
        # The title of a test.
        gone.concat(given.grep(Prism::StringNode).map(&:location)) if node.receiver.nil? && %i[it scenario test].include?(node.name) && node.block.is_a?(Prism::BlockNode)
        receiver = node.receiver or next
        gone << receiver.location if %i[prepend include].include?(node.name) && EveryValue.constant(receiver) && given.any? && given.all? { selfless?(EveryValue.constant(_1)) }
      end
      gone.each { |place| text[place.start_offset...place.end_offset] = " " * place.length }
      text
    end

    # Whether every module that the texts open under the name keeps its self
    # to itself: no `self`, no `super`, and no call that self answers.
    # @rbs name: String?
    #: (String?) -> bool
    def selfless?(name)
      opened = @texts.keys.select { name && @texts.fetch(_1).include?(name) }.flat_map { |path| tree(path).select { |node| node.is_a?(Prism::ModuleNode) && EveryValue.constant(node.constant_path) == name } }
      opened.any? && opened.all? do |each|
        EveryValue.nodes(each).none? do |node|
          case node
          when Prism::SelfNode, Prism::SuperNode, Prism::ForwardingSuperNode then true
          when Prism::CallNode then node.receiver.nil? && !%i[private public protected raise].include?(node.name)
          else false
          end
        end
      end
    end

    # FactoryBot's proxy is self in the blocks of a factory, and what each of
    # them yields. The rest of what it holds apart stays in the library unless
    # code names its parts.
    #: () -> String?
    def factories
      @texts.keys.find do |path|
        text = @texts.fetch(path)
        next false unless text.match?(/\bfactory\b|FactoryBot|FactoryGirl/)
        next true if text.match?(/\bregister_strategy\b|\bFactoryBot::(?!Syntax::Methods\b)/)

        tree(path).any? do |node|
          next false unless node.is_a?(Prism::CallNode) && FACTORY_BLOCKS.include?(node.name) && (block = node.block).is_a?(Prism::BlockNode)

          !block.parameters.nil? || EveryValue.nodes(block).any?(Prism::SelfNode)
        end
      end
    end

    # The last part of a constant's name, nil for another node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.constant(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? node.name.to_s : nil

    # Every node of a tree, a parent ahead of its parts.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.nodes(root)
      found = [root] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
      found
    end

    # Whether a compiled template uses its builder only as the receiver of a
    # call whose value nothing reads but another such call. A block that such
    # a call takes may be given the builder, or a new one, as its parameter.
    # @rbs code: String
    # @rbs local: Symbol
    #: (String, Symbol) -> bool
    def self.only_called?(code, local)
      result = Trees.parse(code)
      result.success? && nodes(result.value).none? { bound?(_1) } && !kept?(result.value, Set[local], local, nil)
    end

    # Whether the node may give the template's Binding, which hands out each
    # of its locals.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.bound?(node)
      case node
      when Prism::CallNode then node.name == :binding
      when Prism::SymbolNode, Prism::StringNode then node.unescaped == "binding"
      else false
      end
    end

    # Whether something below the node keeps a builder.
    # @rbs node: Prism::Node
    # @rbs builders: Set[Symbol]
    # @rbs local: Symbol
    # @rbs above: Prism::Node?
    #: (Prism::Node, Set[Symbol], Symbol, Prism::Node?) -> bool
    def self.kept?(node, builders, local, above)
      if builder?(node, builders)
        return !(above.is_a?(Prism::DefinedNode) || (above.is_a?(Prism::CallNode) && above.receiver.equal?(node)))
      end

      inner = builders
      if node.is_a?(Prism::CallNode) && (receiver = node.receiver) && built?(receiver, builders)
        # A call of one of the names is the very thing that is asked, and a
        # value that is read may be a builder too.
        return true if NAMES.include?(node.name.to_s)
        return true unless above.is_a?(Prism::StatementsNode) || (above.is_a?(Prism::CallNode) && above.receiver.equal?(node))

        block = node.block
        return true if block.is_a?(Prism::BlockArgumentNode)

        inner += given(node, block, local) if block.is_a?(Prism::BlockNode)
      end
      written = node.is_a?(Prism::LocalVariableOrWriteNode) || node.is_a?(Prism::LocalVariableWriteNode) ? node : nil
      return !made?(written.value) if written && written.name == local

      node.compact_child_nodes.any? { kept?(_1, inner, local, node) }
    end

    # Whether a node is a builder, or a call on one.
    # @rbs node: Prism::Node
    # @rbs builders: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> bool
    def self.built?(node, builders)
      builder?(node, builders) || (node.is_a?(Prism::CallNode) && (receiver = node.receiver) ? built?(receiver, builders) : false)
    end

    # @rbs node: Prism::Node
    # @rbs builders: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> bool
    def self.builder?(node, builders)
      case node
      when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode then builders.include?(node.is_a?(Prism::LocalVariableReadNode) ? node.name : :it)
      when Prism::CallNode then node.variable_call? && builders.include?(node.name)
      else false
      end
    end

    # The parameters of a block that may hold a builder. Jbuilder gives the
    # block of a call with a list each element of it.
    # @rbs call: Prism::CallNode
    # @rbs block: Prism::BlockNode
    # @rbs local: Symbol
    #: (Prism::CallNode, Prism::BlockNode, Symbol) -> Array[Symbol]
    def self.given(call, block, local)
      name = call.name.to_s
      return [] if local == :json && call.arguments && (!name.end_with?("!") || name == "array!")

      own = block.parameters&.then { nodes(_1) } || [] #: Array[Prism::Node]
      own.filter_map { |node| node.name if node.is_a?(Prism::RequiredParameterNode) || node.is_a?(Prism::OptionalParameterNode) || node.is_a?(Prism::RestParameterNode) }.compact + %i[it _1]
    end

    # Whether the value is a builder that the handler makes for the template.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def self.made?(value)
      # Action View writes `xml = xml = ::Builder::XmlMarkup.new(...)`.
      return made?(value.value) if value.is_a?(Prism::LocalVariableWriteNode)

      value.is_a?(Prism::CallNode) && value.name == :new && value.receiver.is_a?(Prism::Node) && value.receiver.slice.match?(/\A(?:::)?(?:JbuilderTemplate|Builder::XmlMarkup)\z/)
    end

    private_class_method :kept?, :built?, :builder?, :given, :made?
  end
end
