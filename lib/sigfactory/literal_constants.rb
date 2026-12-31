# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "prism"
require_relative "closed_world"
require_relative "constant_elements"
require_relative "names/folds"
require_relative "names/given_names"
require_relative "literal"
require_relative "outline"
require_relative "names/app_paths"
require_relative "names/own_scripts"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # The type of each constant the app writes with a literal, as in
  # `MAX_EDIT_MINS = 90`. It is pure: the Ruby texts of the app and the text
  # of its other code in, the type of each constant by its path out. It
  # knows Prism and nothing of Steep, Rails, or files.
  #
  # A read of a constant names its last part, and which class Ruby finds it
  # in depends on when the read runs: before the assignment a class above
  # or around may answer. So the rule asks about the last part alone: every
  # write of the name, on any owner, gives one type. Which owner answers,
  # and when, then does not matter. What a library holds under the name
  # only the booted app can say (Facts#held_constants).
  #
  # Beside the literals it reads calls whose class the text settles and the
  # booted app confirms: one on a number, a list, or a table of keys whose
  # result is of one class whatever it holds, as `5.minutes`, `LIST.to_set`,
  # and `LIST.index_by(&:name)` are, a path below `Rails.root`, a read of
  # another such constant, and `Mutex.new`, where `new` is Ruby's own.
  #
  # A text writes a constant without an assignment through a name and a
  # method that takes one. Both are looked for by their spelling, wherever
  # they stand, so a form this file does not know takes types away in place
  # of going unseen: a string or symbol that spells the constant's name
  # outside a known form takes that name's type, and one that spells a
  # method of RUNNERS, or a computed name that may give one, every type.
  # `nil` gives no type either: a constant that is always nil is written to
  # be replaced.
  module LiteralConstants
    # Taken as given, as a def body's type takes ClosedWorld::METHOD_PREMISE.
    PREMISE = "from the first read during the boot to the last, reloads included, no library holds, writes, or removes a constant " \
      "of that name but what the booted app showed, the app hands no library a value that its Ruby texts and templates do not spell and that the library " \
      "then uses as the name of a constant, as the name of a method, or as code, and a computed require loads one of the app's texts or a library's file" #: String

    # The methods the types of a compound literal stand on: a text that may
    # define one, on any owner or in a refinement, takes those types away.
    FREEZE = %w[freeze].freeze #: Array[String]
    ARITHMETIC = %w[+ - *].freeze #: Array[String]

    DURATION = "::ActiveSupport::Duration" #: String
    LIST = "::Array[untyped]" #: String
    TABLE = "::Hash[untyped, untyped]" #: String
    # A list or a table whose elements have a type (holding).
    HOLDING = /\A::(?:Array\[|Hash\[untyped, )(?!untyped\])/ #: Regexp
    SET = "::Set[untyped]" #: String
    PATH = "::Pathname" #: String
    # Active Support's names on every number, the ones on Integer alone, and
    # its sizes in bytes.
    UNITS = %w[second seconds minute minutes hour hours day days week weeks fortnight fortnights].freeze #: Array[String]
    CALENDAR = %w[month months year years].freeze #: Array[String]
    SIZES = %w[byte bytes kilobyte kilobytes megabyte megabytes gigabyte gigabytes terabyte terabytes petabyte petabytes exabyte exabytes zettabyte zettabytes].freeze #: Array[String]
    # What a call with no argument gives, by the type of its receiver. The
    # booted app holds a value of that class under the constant, so each
    # line says only that the class does not depend on the run.
    GIVEN = {
      "::Integer" => { **[*UNITS, *CALENDAR].to_h { [_1, DURATION] }, **SIZES.to_h { [_1, "::Integer"] } },
      "::Float" => { **UNITS.to_h { [_1, DURATION] }, **SIZES.to_h { [_1, "::Float"] } },
      DURATION => { "to_i" => "::Integer" },
      LIST => { "to_a" => LIST, "to_set" => SET },
      SET => { "to_a" => LIST, "to_set" => SET },
      TABLE => { "to_a" => LIST, "keys" => LIST, "values" => LIST }
    }.freeze #: Hash[String, Hash[String, String]]
    # The calls of GIVEN, and freeze, that give the receiver itself, so a
    # method on one is a method on the other.
    SAME = %i[freeze to_a to_set].freeze #: Array[Symbol]
    # Every name but an operator that a type here stands on.
    NAMED_METHODS = [*FREEZE, *GIVEN.values.flat_map(&:keys), "merge", "join", "root", "public_path"].uniq.freeze #: Array[String]
    NUMBERS = %w[::Integer ::Float].freeze #: Array[String]

    # The classes that answer a call on a text, a list, a table of keys, or a
    # range.
    TEXTS = %w[String Comparable Object Kernel BasicObject].freeze #: Array[String]
    LISTS = %w[Array Enumerable Comparable Object Kernel BasicObject].freeze #: Array[String]
    TABLES = %w[Hash Enumerable Object Kernel BasicObject].freeze #: Array[String]
    SPANS = %w[Range Enumerable Object Kernel BasicObject].freeze #: Array[String]
    # What a call on one gives, whatever the values are, first with no block
    # and then with one.
    LISTED = { sort: LIST, uniq: LIST, compact: LIST, flatten: LIST, reverse: LIST, to_a: LIST, "+": LIST, "-": LIST, "|": LIST, "&": LIST,
               to_h: TABLE, index_with: TABLE, to_set: SET, join: "::String", size: "::Integer", length: "::Integer" }.freeze #: Hash[Symbol, String]
    LISTED_BY = { map: LIST, collect: LIST, flat_map: LIST, filter_map: LIST, select: LIST, filter: LIST, reject: LIST, sort: LIST, sort_by: LIST, uniq: LIST,
                  partition: LIST, to_h: TABLE, index_by: TABLE, index_with: TABLE, group_by: TABLE }.freeze #: Hash[Symbol, String]
    KEYED = { compact: TABLE, keys: LIST, values: LIST, to_a: LIST, merge: TABLE, invert: TABLE, slice: TABLE, except: TABLE, to_h: TABLE, transform_keys: TABLE,
              size: "::Integer", length: "::Integer" }.freeze #: Hash[Symbol, String]
    KEYED_BY = { map: LIST, collect: LIST, flat_map: LIST, filter_map: LIST, sort_by: LIST, select: TABLE, filter: TABLE, reject: TABLE, merge: TABLE,
                 transform_keys: TABLE, transform_values: TABLE, to_h: TABLE }.freeze #: Hash[Symbol, String]
    # Those of the calls on a list and on a table that give nothing but
    # elements of it, or values of the table.
    HANDING = { LIST => %i[sort uniq reverse select filter reject sort_by index_by], TABLE => %i[values slice except select filter reject transform_keys] }.freeze #: Hash[String, Array[Symbol]]
    SPANNED = { to_a: LIST, to_set: SET }.freeze #: Hash[Symbol, String]
    SPANNED_BY = LISTED_BY.except(:uniq, :sort).freeze #: Hash[Symbol, String]
    # What the type of an object made by a class starts with, before the class
    # as the text writes it. The booted app says which class that is.
    MADE = "new " #: String
    # The same for a class or a module that is an element itself.
    OF = "class " #: String

    EVALS = %i[eval class_eval module_eval instance_eval].freeze #: Array[Symbol]
    # The calls that run a method by the name in their first argument.
    SENDS = %i[send public_send __send__ try try!].freeze #: Array[Symbol]
    # The names that write a constant, run a string, or reach one that does.
    RUNNERS = [:const_set, *EVALS, *SENDS, *ClosedWorld::METHOD_OBJECTS].map(&:to_s).freeze #: Array[String]
    # The same, and Ruby's load, for a call that makes a method object of a
    # name: the text no longer says which file such a load runs.
    TAKEN = [*RUNNERS, "load"].freeze #: Array[String]
    # The methods whose very name, spelled as a string or a symbol or
    # defined again, may write a constant: some call runs it.
    WRITERS = %w[const_set eval class_eval module_eval instance_eval stub_const stub_consts as_stubbed_const const_missing const_added
                 autoload concerning define_method define_singleton_method load].freeze #: Array[String]
    # The calls that make one class for a constant.
    MAKES = %w[Struct.new Data.define Class.new].freeze #: Array[String]
    # The calls that make a method, or an enumerator, that runs another by
    # its name.
    FORWARDERS = %i[delegate def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate def_single_delegator
                    def_single_delegators single_delegate add_observer to_enum enum_for].freeze #: Array[Symbol]
    # The calls whose value is a block and no name of a method. What they
    # are given is read where they are called.
    BLOCKS = %i[lambda proc method public_method instance_method to_proc curry new].freeze #: Array[Symbol]
    # The calls that only read a constant by the name they are given, or
    # change nothing of its value.
    READERS = %i[const_get const_defined? const_source_location autoload? private_constant public_constant deprecate_constant remove_const].freeze #: Array[Symbol]
    # The calls that only ask what class a value is of.
    KINDS = %i[is_a? kind_of? instance_of? === == !=].freeze #: Array[Symbol]
    # What stands for a part of a string that the text does not show.
    ROOT = AppPaths::ROOT #: String
    # The calls that keep an argument, which may change it in place later.
    KEEPERS = %i[<< push append unshift prepend insert concat store []=].freeze #: Array[Symbol]
    # The constants Ruby itself sets when a script runs.
    RUBYS = %w[DATA].freeze #: Array[String]
    ASSIGNED = /\b([[:upper:]]\w*)\s*(?:\|\||&&|[-+*\/%|&^]|<<|>>|\*\*)?=(?![=~>])/ #: Regexp
    # The calls on a constant that give its value methods of its own.
    REOPENERS = %i[extend singleton_class define_singleton_method instance_eval instance_exec].freeze #: Array[Symbol]
    # The hooks that can answer a name with no write, or write one unasked.
    HOOKS = %w[const_missing const_added].freeze #: Array[String]
    # The calls that define a method by the name in their first argument.
    DEFINERS = %i[define_method define_singleton_method alias_method].freeze #: Array[Symbol]
    # What a text that Prism does not read may hold, a template or a string
    # of code: a name that writes a constant or runs a string, or a call by
    # a computed name with something to hand it.
    CODE = /\b(?:const_set|const_missing|const_added|stub_consts?|as_stubbed_const|eval|class_eval|module_eval|instance_eval|InstructionSequence)(?!\w)
            |(?:\.|::|<%=?\s*)\s*(?:__send__|public_send|send|try!?)\b(?!\s*\(?\s*:\w|\s*\([^,()*&]*\)|\s*[^\s(:\w])
            |(?<![\w.:])(?:__send__|public_send|send)\((?!\s*:\w|[^,()*&]*\))
            |(?:\.|::)\s*(?:public_|instance_)?method\s*\((?!\s*:\w)
            |\(&[^\W[:upper:]\d]\w*\)/x #: Regexp
    # A template of its own in a call that may stand in a template or a
    # string of code. Other files use the word for keys of their own.
    INLINE = /\binline:(?!\w)/ #: Regexp
    # A load in a template, or its name as a symbol. Prose uses the word, so
    # no string is asked, and no comment but the one whose defaults Rails
    # runs.
    LOAD = /(?:<%(?!\#(?!\s*locals:))|^\s*[-=~])(?:(?!%>).)*?(?:(?<![\w.:@"'-])(?:(?:::)?Kernel\.)?load[\s(]+[\w"':(]|(?<![\w:]):load\b(?!:))/ #: Regexp
    # The names such a text spells other than to read the constant: in
    # quotes, as a symbol, assigned, or opened as a class.
    SPELLED = /(?:["']|::)([[:upper:]]\w*)["']|(?<!:):([[:upper:]]\w*)|#{ASSIGNED}|\b([[:upper:]]\w*)\s*,[^\n=]*=(?![=~>])
               |\brescue\b[^\n;]*=>\s*(?:[\w:]*::)?([[:upper:]]\w*)|\b(?:class|module|for)\s+(?:[\w:]*::)?([[:upper:]]\w*)/x #: Regexp
    # The methods of NAMED_METHODS and ARITHMETIC such a text defines.
    DEFINED = /\b(?:def\s+(?:[\w:]+\.)?|alias\s+:?)((?:#{NAMED_METHODS.join("|")})\b|[-+*](?!\*))/ #: Regexp
    # The encodings whose bytes Prism, Ruby, and a search here read alike. In
    # another, a character may end in the byte of a quote or a backslash.
    EXACT = [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].freeze #: Array[Encoding]
    # The encoding the first line of a template names.
    NAMED = /\A.*?coding\s*[:=]\s*["']?([\w.-]+)/n #: Regexp

    # One write of a constant. path is its full name where the text settles
    # it: a statement of a class or module body, nested by plain names.
    # value is the node written, nil where the text does not show it, and
    # opened says that a class or module statement writes it.
    Write = Data.define(
      :name, #: String
      :path, #: String?
      :value, #: Prism::Node?
      :opened #: bool
    )

    # The type of each constant, by its path, that the texts settle.
    # templates are the texts that an engine turns into code, and others
    # those that run only where a load names their file. Of both, one that
    # Prism takes is read as Ruby, whatever its file is called, and a
    # template is searched too, as a comment of Ruby may be code there.
    # skipped are the folders whose files are in none of the three, and
    # linked says that some of the texts are run through a link. readable are
    # the paths whose name the booted app shows in no library, so a value of
    # another constant may read one. held has the class of the value of each
    # constant that the booted app holds, and elements the classes in each
    # list and table of those (Facts#held_elements). answered says whether a definition
    # of the texts may answer a name on an object of one of the classes, or
    # on the class itself.
    # @rbs texts: Hash[String, String]
    # @rbs templates: Array[String]
    # @rbs others: Array[String]
    # @rbs skipped: Array[String]
    # @rbs linked: bool
    # @rbs readable: Array[String]
    # @rbs held: Hash[String, String]
    # @rbs elements: Hash[String, Array[String]]
    # @rbs answered: ^(String, Array[String], bool) -> bool
    #: (Hash[String, String], ?Array[String], ?Array[String], ?skipped: Array[String], ?linked: bool, ?readable: Array[String], ?held: Hash[String, String], ?elements: Hash[String, Array[String]], ?answered: ^(String, Array[String], bool) -> bool) -> Hash[String, String]
    def self.types(texts, templates = [], others = [], skipped: [], linked: false, readable: [], held: {}, elements: {}, answered: ->(_, _, _) { true })
      none = {} #: Hash[String, String]
      ruby, rest = others.partition { ruby?(_1) }
      trees = texts.transform_values { tree(_1) }
      unplaced = [*ruby, *templates.select { ruby?(_1) }].map { tree(_1) }
      return none if [*trees.values, *unplaced].include?(nil) || templates.any? { reencoded?(_1) }

      placed = trees.compact
      handed = {} #: Hash[Prism::Node, Array[String]]
      placed.each { |path, tree| handed.merge!(GivenNames.reads(path, texts.fetch(path), tree)) }
      searched = templates + rest
      # A template may call a macro as well, with a name it computes.
      every = placed.to_a #: Array[[String, Prism::Node]]
      unplaced.each { every << ["", _1] if _1 }
      macros = Redefined.macro_calls(every, handed).reject { |name, _| searched.any? { |text| text.b.include?(name.to_s.b) } }
      apart = OwnScripts.of(texts, placed, templates + others)
      mails = Set.new.compare_by_identity #: Set[Prism::Node]
      placed.each do |path, tree|
        sent = GivenNames.mails_in(path, texts.fetch(path))
        Trees.nodes(tree).each { mails << _1 if _1.is_a?(Prism::CallNode) && sent.include?(_1.location.start_offset) } unless sent.empty?
      end
      listed = Set.new.compare_by_identity #: Set[Prism::Node]
      placed.each { |path, tree| listed.merge(GivenNames.loads(path, texts.fetch(path), tree)) }
      reader = Reader.new(placed, unplaced.compact, skipped:, linked:, handed:, macros:, apart:, mails:, listed:)
      templates.each { reader.template(_1) }
      rest.each { reader.search(_1) }
      reader.run
      reader.types(readable, held, elements, answered, templates + rest)
    end

    # Whether Ruby runs the text, whatever its file is called.
    #: (String) -> bool
    def self.ruby?(text) = Prism.parse_success?(text)

    # The tree of a Ruby text, nil where Ruby refuses the text, as it does
    # one with bytes that are no UTF-8 outside a comment, or where the text
    # names an encoding whose strings are not read here.
    #: (String) -> Prism::Node?
    def self.tree(text)
      parsed = Trees.parse(text)
      parsed.value if parsed.success? && EXACT.include?(parsed.encoding)
    end

    # Whether a template names an encoding that is not read here.
    #: (String) -> bool
    def self.reencoded?(text)
      named = text.b[NAMED, 1]
      !named.nil? && EXACT.none? { |encoding| encoding.names.any? { _1.casecmp?(named) } }
    end

    # Collects the writes of every text, and whether one may write a name
    # it does not give.
    class Reader
      # @rbs @defined: Set[String]
      # @rbs @trees: Hash[String, Prism::Node]
      # @rbs @unplaced: Array[Prism::Node]
      # @rbs @skipped: Array[String]
      # @rbs @linked: bool
      # @rbs @path: String?
      # @rbs @own: Set[String]?

      # @rbs @known: Set[Prism::Node]
      # @rbs @spelled: Set[String]
      # @rbs @writes: Array[Write]
      # @rbs @reopened: Set[String]
      # @rbs @unknown: bool
      # Whether some def named load hands what it is given to Kernel's, and
      # whether a load on another constant names a file that is no text here.
      # @rbs @passing: bool
      # @rbs @elsewhere: bool
      # @rbs @program: Prism::Node?
      # @rbs @def: Prism::DefNode?
      # @rbs @handed: Hash[Prism::Node, Array[String]]
      # @rbs @mails: Set[Prism::Node]
      # @rbs @listed: Set[Prism::Node]
      # @rbs @macros: Hash[Symbol, Array[Array[Prism::Node]]]
      # @rbs @apart: Set[String]
      # @rbs @started: bool
      # The keys of hashes, which name no method, the writes by name, the
      # names a value may read, and the type of each name asked, nil while it
      # is asked.
      # @rbs @keys: Set[Prism::Node]
      # @rbs @named: Hash[String, Array[Write]]
      # @rbs @readable: Set[String]
      # @rbs @settled: Hash[String, String?]
      # @rbs @held: Hash[String, String]
      # @rbs @elements: Hash[String, Array[String]]
      # The types of elements that are a class or an object of one.
      # @rbs @classes: Set[String]
      # @rbs @answered: ^(String, Array[String], bool) -> bool
      # The path of the constant whose value is read.
      # @rbs @around: String?
      # The names whose lists and tables keep their elements, and those whose
      # elements are asked for.
      # @rbs @kept: Set[String]
      # @rbs @asked: Set[String]
      # Names whose reads may carry their element type to a mutable copy.
      # @rbs @copied: Set[String]

      # unplaced are the trees of the texts whose path says nothing here.
      # handed has the names that a read a send calls by can give
      # (GivenNames.reads), macros the arguments of each method whose calls
      # the texts show (Redefined.macro_calls), and apart the scripts that
      # run without the app (OwnScripts).
      # @rbs trees: Hash[String, Prism::Node]
      # @rbs unplaced: Array[Prism::Node]
      # @rbs skipped: Array[String]
      # @rbs linked: bool
      # @rbs handed: Hash[Prism::Node, Array[String]]
      # @rbs macros: Hash[Symbol, Array[Array[Prism::Node]]]
      # @rbs apart: Set[String]
      # @rbs mails: Set[Prism::Node] -- the calls that GivenNames.mails_in gives
      #: (Hash[String, Prism::Node], Array[Prism::Node], skipped: Array[String], linked: bool, handed: Hash[Prism::Node, Array[String]], macros: Hash[Symbol, Array[Array[Prism::Node]]], apart: Set[String], mails: Set[Prism::Node], listed: Set[Prism::Node]) -> void
      def initialize(trees, unplaced, skipped:, linked:, handed:, macros:, apart:, mails:, listed:)
        @mails = mails
        @listed = listed
        @def = nil
        @handed = handed
        @macros = macros
        @apart = apart
        @started = false
        @trees = trees
        @unplaced = unplaced
        @skipped = skipped
        @linked = linked
        @path = nil
        @own = nil

        @known = Set.new.compare_by_identity
        @keys = Set.new.compare_by_identity
        @named = {}
        @readable = Set.new
        @settled = {}
        @held = {}
        @elements = {}
        @answered = ->(_, _, _) { true }
        @around = nil
        @kept = Set.new
        @asked = Set.new
        @copied = Set.new
        @spelled = Set.new(RUBYS)
        @defined = Set.new
        @writes = []
        @reopened = Set.new
        @unknown = false
        @passing = false
        @elsewhere = false
        @program = nil
      end

      #: () -> void
      def run
        (@trees.keys - @apart.to_a).each do |path|
          @path = path
          read(@trees.fetch(path))
        end
        # A constant of a script that runs without the app is another one.
        # Its writes count all the same, since a check may read both.
        unknown, passing, elsewhere = @unknown, @passing, @elsewhere
        @apart.each do |path|
          @path = path
          read(@trees.fetch(path), nil)
        end
        @unknown, @passing, @elsewhere = unknown, passing, elsewhere unless @started
        @path = nil
        @unplaced.each do |tree|
          idle(tree)
          read(tree)
        end
      end

      # Bytes that are no UTF-8 are no code: a template that says nothing of
      # its encoding runs as UTF-8, and Ruby refuses a name that is none.
      #: (String) -> void
      def template(text)
        @unknown = true if text.scrub.match?(LOAD)
        code(text)
      end

      # A text that Prism does not read as Ruby, for the names it spells and
      # for what may write one.
      #: (String) -> void
      def search(text)
        text = text.scrub
        @unknown = true if text.match?(CODE)
        text.scan(SPELLED) { |names| @spelled.merge([*names].compact) }
        text.scan(DEFINED) { define($1.to_s) }
      end

      # @rbs readable: Array[String]
      # @rbs held: Hash[String, String]
      # @rbs elements: Hash[String, Array[String]]
      # @rbs answered: ^(String, Array[String], bool) -> bool
      # @rbs unparsed: Array[String]
      #: (Array[String], Hash[String, String], Hash[String, Array[String]], ^(String, Array[String], bool) -> bool, Array[String]) -> Hash[String, String]
      def types(readable, held, elements, answered, unparsed)
        none = {} #: Hash[String, String]
        return none if @unknown || (@passing && @elsewhere)

        @held = held
        @elements = elements
        @classes = Set.new #: Set[String]
        @answered = answered
        # A method given to an alias is on the value of the other name.
        @writes.each { |write| shared(write.value)&.then { @reopened << _1 if @reopened.include?(write.name) } }
        @named = @writes.group_by(&:name)
        shown = readable.to_set
        @readable = @named.select { |_, writes| writes.all? { shown.include?(_1.path.to_s) } }.keys.to_set
        gathered = @named.keys.select { [LIST, TABLE].include?(settled(_1)) }
        @copied.clear
        @kept = ConstantElements.kept(gathered, [*@trees.values, *@unplaced], unparsed, frozen: ->(name) { @named.fetch(name).all? { frozen?(_1.value) } },
                                                                                       answered: ->(name) { answered.call(name, [*LISTS, *TABLES].uniq, false) }) { |name| @copied << name }.to_set
        @named.each_with_object(none) do |(name, writes), found|
          type = settled(name) or next
          type = holding(name, type)
          writes.each { |write| (path = write.path) && found[path] = type }
        end
      end

      # nesting is the names of the classes and modules around the node, nil
      # where a constant written there has no path the text settles.
      # @rbs node: Prism::Node
      # @rbs nesting: Array[String]?
      #: (Prism::Node, ?Array[String]?) -> void
      def read(node, nesting = [])
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = Outline.written(node.constant_path)
          # `class A::B` opens A as well, a class or a module and no literal.
          nesting = nested(nesting, path)
          if path
            parts = nesting&.join("::").to_s.split("::")
            names = path.delete_prefix("::").split("::")
            names.each_with_index { |name, index| write(name, nil, parts.empty? ? nil : parts[0..index - names.size].to_a.join("::"), opened: true) }
          else
            write(nil)
          end
        when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode
          spell(node.unescaped, key: @keys.include?(node)) unless @known.include?(node)
          define(node.unescaped) if node.is_a?(Prism::SymbolNode) && ARITHMETIC.include?(node.unescaped) && !@known.include?(node)
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode
          unless @known.include?(node)
            @unknown = true if composed?(node) || commanded?(node)
            code(node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub : "given" }.join)
          end
        when Prism::SingletonClassNode
          reopen(node.expression)
          nesting = nil
        when Prism::BlockNode, Prism::LambdaNode then nesting = nil
        when Prism::WhenNode then known(node.conditions)
        when Prism::DefNode
          reopen(node.receiver)
          @passing = true if node.name == :load && supers?(node.body)
          define(node.name.to_s)
          # `__method__` and a hook hand the name on.
          @spelled << node.name.to_s
          nesting = nil
        when Prism::ProgramNode then @program = node
        when Prism::StatementsNode, Prism::ArrayNode, Prism::ParenthesesNode then nil
        when Prism::AssocNode
          @keys << node.key
          inline(node)
        when Prism::ConstantWriteNode
          write(node.name.to_s, node.value, nesting && !nesting.empty? ? [*nesting, node.name].join("::") : nil)
        when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
          write(node.name.to_s)
        when Prism::ConstantPathWriteNode then write(node.target.name&.to_s, node.value)
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then write(node.target.name&.to_s)
        when Prism::ConstantPathTargetNode then write(node.name&.to_s)
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          @unknown = true if compiler?(node) || (%i[Kernel Struct].include?(node.name) && !@known.include?(node))
          # ERB::Util only escapes text, and RubyVM::YJIT only sets the compiler.
          return if %w[ERB::Util RubyVM::YJIT].include?(node.slice.delete_prefix("::"))
        when Prism::BlockArgumentNode
          @unknown = true if named_block?(node.expression)
          runs(node.expression)
        when Prism::AliasMethodNode
          @unknown = true if runner?(node.old_name)
          defines(node.new_name)
        when Prism::CallNode
          reopen(node.receiver) if REOPENERS.include?(node.name)
          call(node)
          nesting = nil unless node.receiver.nil? && node.block.nil?
        else nesting = nil
        end
        around = @def
        @def = node if node.is_a?(Prism::DefNode)
        node.compact_child_nodes.each { read(_1, nesting) }
        @def = around
      end

      private

      # @rbs name: String?
      # @rbs value: Prism::Node?
      # @rbs path: String?
      # @rbs opened: bool
      #: (String?, ?Prism::Node?, ?String?, ?opened: bool) -> void
      def write(name, value = nil, path = nil, opened: false)
        name ? @writes << Write.new(name:, path:, value:, opened:) : @unknown = true
      end

      #: (String) -> void
      def define(name)
        @defined << name
        @unknown = true if HOOKS.include?(name) || (RUNNERS.include?(name) && !ClosedWorld::METHOD_OBJECTS.include?(name.to_sym))
      end

      # A string or a symbol outside the forms this class knows.
      # @rbs text: String
      # @rbs key: bool -- whether it is the key of a hash
      #: (String, ?key: bool) -> void
      def spell(text, key: false)
        text = text.scrub
        @unknown = true if WRITERS.include?(text) || text == "ERB" || Outline::STRING_RUNNERS.include?(text)
        define(text) if FREEZE.include?(text) || (NAMED_METHODS.include?(text) && !key)
        named(text)
        code(text)
      end

      # A string that names a constant.
      #: (String) -> void
      def named(text)
        name = text.scrub[/(?:\A|::)([[:upper:]]\w*)\z/, 1]
        @spelled << name if name
      end

      # A string may be code, whoever runs it: `delegate :a, to: "code"` and
      # `trap("USR1", "code")` do.
      #: (String) -> void
      def code(text)
        @unknown = true if text.scrub.match?(INLINE)
        search(text)
      end

      # Whether a string with interpolations may give a name of WRITERS and
      # says part of it: `"const_#{kind}"`. One that says no part of a name
      # counts where a call takes it.
      #: (Prism::InterpolatedStringNode | Prism::InterpolatedSymbolNode | Prism::InterpolatedXStringNode) -> bool
      def composed?(node)
        said = node.parts.sum { _1.is_a?(Prism::StringNode) ? _1.unescaped.size : 0 }
        said > 3 && runner?(node, WRITERS)
      end

      # Whether a string is code that calls a method of WRITERS or RUNNERS by
      # a name of which it says part, as "Card.const_#{:set}(...)" does. A
      # command that starts Ruby needs to say no part.
      #: (Prism::InterpolatedStringNode | Prism::InterpolatedSymbolNode | Prism::InterpolatedXStringNode) -> bool
      def commanded?(node)
        text = node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.scrub.delete(ROOT) : ROOT }.join
        starts = text.match?(/\b(?:ruby|runner)\b/)
        text.scan(/(?:\.|::)\s*([a-z_]*#{ROOT}[a-z_#{ROOT}]*)/).flatten.compact.any? do |name|
          next false unless starts || name.delete(ROOT).size > 3

          pattern = name.split(ROOT, -1).map { Regexp.escape(_1) }.join(".*")
          [*WRITERS, *RUNNERS].any? { _1.match?(/\A#{pattern}\z/) }
        end
      end

      # The literals that a file only states, as one of JSON does. They run
      # nothing, so they are searched as the text of any other file is.
      #: (Prism::Node) -> void
      def idle(node)
        case node
        when Prism::ProgramNode, Prism::StatementsNode, Prism::HashNode, Prism::ArrayNode, Prism::AssocNode then node.compact_child_nodes.each { idle(_1) }
        when Prism::StringNode, Prism::SymbolNode
          known([node])
          named(node.unescaped)
          search(node.unescaped)
        when Prism::InterpolatedStringNode
          known([node])
          node.parts.each { idle(_1) }
        end
      end

      # The nodes hold names a known form reads.
      #: (Array[Prism::Node?]) -> void
      def known(nodes) = @known.merge(nodes.compact)

      # The names a call or an alias defines, of those the types stand on.
      #: (Prism::Node?) -> void
      def defines(name)
        [*HOOKS, *NAMED_METHODS, *ARITHMETIC].each { define(_1) if runner?(name, [_1]) }
      end

      #: (Array[String]) -> bool
      def rubys?(names) = names.none? { @defined.include?(_1) }

      #: (Array[String]?, String?) -> Array[String]?
      def nested(nesting, path)
        return nil if nesting.nil? || path.nil?
        # `module A; class B::C` opens a B that Ruby looks up from A.
        return nesting.empty? ? [path.delete_prefix("::")] : nil if path.include?("::")

        [*nesting, path]
      end

      # A value the text gives methods of its own answers them ahead of its class.
      #: (Prism::Node?) -> void
      def reopen(node)
        if node.is_a?(Prism::ParenthesesNode)
          body = node.body
          return reopen(body.is_a?(Prism::StatementsNode) ? body.body.last : body)
        end
        @reopened << node.name.to_s if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
      end

      #: (Prism::Node?) -> bool
      def supers?(node)
        return false if node.nil?

        node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) || node.compact_child_nodes.any? { supers?(_1) }
      end

      # A class that turns a string into code that runs.
      #: (Prism::ConstantReadNode | Prism::ConstantPathNode) -> bool
      def compiler?(node)
        name = node.name.to_s
        name == "ERB" || Outline::STRING_RUNNERS.include?(name)
      end

      #: (Prism::CallNode) -> void
      def call(node)
        arguments = node.arguments&.arguments || []
        first = arguments.first
        defines(first) if DEFINERS.include?(node.name)
        known(arguments) if READERS.include?(node.name) || node.receiver&.slice == "ENV"
        # Kernel and Struct in any other place may be the receiver of a load
        # or a new later, which then says no name of them.
        known([node.receiver]) if %w[Kernel ::Kernel Struct ::Struct].include?(node.receiver&.slice)
        known(arguments) if KINDS.include?(node.name)
        if EVALS.include?(node.name) then expanded(node, first) || evaluate(first)
        elsif SENDS.include?(node.name) && !@mails.include?(node)
          sent(first, arguments.drop(1))
          # A runner with nothing to run or to set raises.
          @unknown = true if (arguments.size > 1 || hidden?(arguments)) && (hidden?(arguments.first(1)) || runner?(first))
          if runner?(first, ["load"])
            @unknown = true if arguments.size > 1 && !loaded?(arguments[1])
            known([first])
          end
          runs(first)
          refined if literal(first) == "using"
        elsif Folds::NAMES.include?(node.name)
          runners = Folds.names(arguments, node.block)
          @unknown = true if runners.any? { runner?(_1, TAKEN) }
          runners.each { runs(_1) }
        elsif ClosedWorld::METHOD_OBJECTS.include?(node.name)
          @unknown = true if first && runner?(first, TAKEN)
          runs(first)
          refined if literal(first) == "using"
        end
        globbed(node)
        operators(node, arguments)
        forwarded(node.name == :add_observer && !hidden?(arguments) ? arguments.drop(1) : arguments) if FORWARDERS.include?(node.name)
        case node.name
        when :to_proc then @unknown = true if named_block?(node.receiver)
        when :const_set then set(literal(first), arguments)
        when :stub_const then stub(node, arguments)
        when :stub_consts
          @unknown = true unless first.is_a?(Prism::KeywordHashNode) && arguments.size == 1 && first.elements.all? { _1.is_a?(Prism::AssocNode) && literal(_1.key) }
        when :as_stubbed_const
          double = node.receiver
          name = double.arguments&.arguments&.first if double.is_a?(Prism::CallNode)
          @unknown = true unless literal(name) || (name.is_a?(Prism::InterpolatedStringNode) && tail(name))
        when :autoload then write(literal(node.receiver.nil? || arguments.size == 2 ? first : nil))
        when :concerning then @unknown = true unless literal(first)
        when :new
          # `Struct.new("Limit")` writes Struct::Limit.
          named = first.nil? || literal(first) || first.is_a?(Prism::KeywordHashNode)
          @unknown = true if %w[Struct ::Struct].include?(node.receiver&.slice) && !named
        when :using then refined if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when :load
          unless @known.include?(node) || @listed.include?(node) || loaded?(first)
            kernels?(node, arguments) ? @unknown = true : @elsewhere = true
          end
        when :import, :load_rakefile, :eval_gemfile
          # Rake and Bundler run the file at the path as Ruby code.
          @unknown = true unless (node.name == :import && node.receiver) || (arguments.empty? && node.block.nil?) || loaded?(first)
        when :alias_method then @unknown = true if arguments.size != 2 || runner?(arguments[1])
        when :const_get
          # The class of a computed name can turn a string into code.
          name = literal(first)
          @unknown = true if name && name.split("::").any? { _1 == "ERB" || Outline::STRING_RUNNERS.include?(_1) }
        when :[]= then @unknown = true if literal(first) == "inline"
        end
      end

      # A call by a name that the text gives, itself or through its callers,
      # is the call of each such name.
      # @rbs name: Prism::Node?
      # @rbs given: Array[Prism::Node]
      #: (Prism::Node?, Array[Prism::Node]) -> void
      def sent(name, given)
        spelled = literal(name)
        names = spelled ? [spelled] : (name && @handed[name]) || [] #: Array[String]
        forwarded(given) if FORWARDERS.any? { names.include?(_1.name) }
        defines(given.first) if DEFINERS.any? { names.include?(_1.name) }
        @unknown = true if names.include?("alias_method") && (given.size != 2 || runner?(given[1]))
      end

      # Whether a call of load may be Kernel's, which runs a file as Ruby
      # code and takes its path. YAML.load is not; what a variable or a call
      # gives may be Kernel itself, or an object whose own load calls super.
      #: (Prism::CallNode, Array[Prism::Node]) -> bool
      def kernels?(node, arguments)
        receiver = node.receiver
        case receiver
        when nil, Prism::SelfNode then true
        when Prism::ConstantReadNode, Prism::ConstantPathNode then receiver.name == :Kernel
        else !arguments.empty?
        end
      end

      # The names a call makes methods of, each of which runs another.
      #: (Array[Prism::Node]) -> void
      def forwarded(names)
        @unknown = true if names.any? { !literal(_1) && !_1.is_a?(Prism::KeywordHashNode) && !_1.is_a?(Prism::ConstantReadNode) && !_1.is_a?(Prism::ConstantPathNode) }
      end

      # The node names a method that the call around it runs. Anywhere else
      # the name may be handed to a call that defines it, as attr_accessor.
      #: (Prism::Node?) -> void
      def runs(node)
        known([node]) if [*NAMED_METHODS, *ARITHMETIC].include?(literal(node))
      end

      # A string such as "-" is most often text. It counts as the name of a
      # method where a class may be told to define it.
      #: (Prism::CallNode, Array[Prism::Node]) -> void
      def operators(node, arguments)
        return unless FORWARDERS.include?(node.name) || (node.receiver || node).then { |on| on == node || on.is_a?(Prism::SelfNode) || on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode) }

        arguments.each { define(_1.unescaped) if _1.is_a?(Prism::StringNode) && ARITHMETIC.include?(_1.unescaped) && !@known.include?(_1) }
      end

      # A refinement of a library may hold another freeze or +, and no
      # method of the class then shows it.
      #: () -> void
      def refined = [*NAMED_METHODS, *ARITHMETIC].each { define(_1) }

      # `render(inline: code)` runs a template that no file holds. The key
      # counts in any hash, which a call may be handed later.
      #: (Prism::AssocNode) -> void
      def inline(node)
        return if literal(node.key) != "inline" || @known.include?(node.key)

        code = literal(node.value)
        @unknown = true if code.nil? ? !node.value.is_a?(Prism::TrueNode) && !node.value.is_a?(Prism::FalseNode) : [CODE, INLINE, LOAD, ASSIGNED].any? { code.match?(_1) }
      end

      # Whether the file a load names is one of the texts: the very path, as
      # another file whose path ends the same way says nothing of this one.
      #: (Prism::Node?) -> bool
      def loaded?(argument)
        return local_values(argument.name).then { |values| !values.nil? && values.all? { loaded?(_1) } } if argument.is_a?(Prism::LocalVariableReadNode)
        # The binstub of a gem loads a file of that gem.
        return true if argument.is_a?(Prism::CallNode) && argument.name == :bin_path && argument.receiver&.slice&.delete_prefix("::") == "Gem"

        path = placed(argument)
        # The app runs a script that it loads, however it spells the path.
        @started = true if @apart.include?(path) && !@apart.include?(@path)
        !path.nil? && @trees.key?(path)
      end

      # The loads of a block that runs over the Ruby files of a folder, as in
      # the Rails guide's `Dir.glob("#{overrides}/**/*_override.rb").each { load _1 }`.
      # Each Ruby file of the app is one of the texts, but for those of the
      # folders the caller skipped.
      #: (Prism::CallNode) -> void
      def globbed(node)
        block = node.block
        return unless node.name == :each && block.is_a?(Prism::BlockNode)

        given = globs(node.receiver)
        return unless given.size == 1 && whole?(paths.resolve(given.first))

        nodes = [block.body].compact #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        parameters = block.parameters
        requireds = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds || [] : [] #: Array[Prism::Node]
        only = requireds.first
        name = only.is_a?(Prism::RequiredParameterNode) ? only.name : :_1
        return if nodes.any? { _1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::BlockNode) }

        nodes.each do |call|
          next unless call.is_a?(Prism::CallNode) && call.name == :load

          loads = call.arguments&.arguments || []
          path = loads.first
          known([call]) if loads.size == 1 && (path.is_a?(Prism::ItLocalVariableReadNode) || (path.is_a?(Prism::LocalVariableReadNode) && path.name == name))
        end
      end

      # The patterns of a list of files, sorted or not.
      #: (Prism::Node?) -> Array[Prism::Node]
      def globs(list)
        return [] unless list.is_a?(Prism::CallNode)
        return globs(list.receiver) if %i[sort to_a uniq].include?(list.name) && list.arguments.nil? && list.block.nil?

        %w[Dir ::Dir].include?(list.receiver&.slice) && !own?("Dir") && %i[glob []].include?(list.name) ? list.arguments&.arguments || [] : []
      end

      # Whether each file a pattern can give is one of the texts: a Ruby file
      # under a folder of the app that holds no skipped one. A link may lead to
      # one under another name.
      #: (String?) -> bool
      def whole?(pattern)
        at = pattern&.scrub&.index(/[*?\[{\\]/)
        return false if @linked || pattern.nil? || !pattern.valid_encoding? || at.nil? || !pattern.end_with?(".rb")

        folder = paths.cleaned("#{pattern[0...at].to_s.rpartition("/").first}/")
        return false if folder.nil? || folder == "." || folder.start_with?("..") || pattern[at..].to_s.include?("..")

        @skipped.none? { "#{_1}/".start_with?("#{folder}/") || folder.start_with?("#{_1}/") }
      end

      # The path from the app's root that a value gives (AppPaths).
      #: (Prism::Node?) -> String?
      def placed(node) = paths.placed(node)

      #: () -> AppPaths
      def paths = AppPaths.new(@path, @program, own: ->(name) { own?(name) }, linked: @linked, locals: ->(name) { local_values(name) })

      # Whether a text defines a method or a constant of the name, or calls
      # a writer of it.
      #: (String) -> bool
      def own?(name)
        own = @own ||= AppPaths.defined([*@trees.values, *@unplaced])
        own.include?(name)
      end

      # The values that the text gives a local of the name, in any def, nil
      # where one is not shown: a parameter, a target of several, a string of
      # code, or a value that a call may change.
      # @rbs name: Symbol
      # @rbs blocks: bool
      #: (Symbol, ?blocks: bool) -> Array[Prism::Node]?
      def local_values(name, blocks: false)
        values = [] #: Array[Prism::Node]
        shown = false
        nodes = [@program].compact #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::LocalVariableWriteNode then values << node.value if node.name == name
          when Prism::CallNode
            return nil if node.name == :local_variable_set || (!blocks && changes?(node, name))
          when Prism::StringNode then return nil if node.unescaped.scrub.match?(/\b#{name}\s*(?:=|<<)/)
          when Prism::ArrayNode, Prism::AssocNode, Prism::SplatNode then return nil if !blocks && node.compact_child_nodes.any? { reads?(_1, name) }
          when Prism::BlockParameterNode
            return nil if node.name == name && !blocks

            shown ||= node.name == name
          # Every other node of a local, a parameter's included, says its
          # name and no value.
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
               Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
               Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockLocalVariableNode
            return nil if node.name == name
          end
        end
        (values.empty? && !shown) || values.any?(Prism::LocalVariableReadNode) ? nil : values
      end

      # Whether the call may change the value of the local in place: one on
      # it, or one that hands it to a method of the app or to a list.
      #: (Prism::CallNode, Symbol) -> bool
      def changes?(node, name)
        receiver = node.receiver
        return true if reads?(receiver, name)
        return false if node.name == :load || (node.arguments&.arguments || []).none? { reads?(_1, name) }

        KEEPERS.include?(node.name) || (own?(node.name.to_s) && !(receiver.is_a?(Prism::ConstantReadNode) && !own?(receiver.name.to_s)))
      end

      #: (Prism::Node?, Symbol) -> bool
      def reads?(node, name) = node.is_a?(Prism::LocalVariableReadNode) && node.name == name

      # The values that the texts give a constant of the name, on any owner,
      # nil where one is not shown.
      #: (Symbol) -> Array[Prism::Node?]
      def constant_values(name)
        nodes = [*@trees.values, *@unplaced]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.filter_map do |node|
          case node
          when Prism::ConstantWriteNode then [node.value] if node.name == name
          when Prism::ConstantPathWriteNode then [node.value] if node.target.name == name
          when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
            [nil] if node.name == name
          when Prism::SymbolNode, Prism::StringNode then [nil] if node.unescaped == name.to_s
          end
        end.flatten(1)
      end

      # The name of a constant that a computed path ends with.
      #: (Prism::InterpolatedStringNode) -> String?
      def tail(node)
        last = node.parts.last
        last.is_a?(Prism::StringNode) ? last.unescaped[/::([[:upper:]]\w*)\z/, 1] : nil
      end

      # A write of the name by a call whose second argument is the value.
      #: (String?, Array[Prism::Node]) -> void
      def set(name, arguments)
        known(arguments.first(1))
        write(name, arguments.size == 2 ? arguments[1] : nil)
      end

      #: (Array[Prism::Node]) -> bool
      def hidden?(arguments) = arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      # `stub_const("Shop::LIMIT", 1)` of RSpec, and the forms that take the
      # module, as an argument or as the receiver.
      #: (Prism::CallNode, Array[Prism::Node]) -> void
      def stub(node, arguments)
        path = arguments.first
        return set(literal(path)&.split("::")&.last, arguments) if literal(path) && node.receiver.nil?

        if path.is_a?(Prism::InterpolatedStringNode) then write(tail(path), arguments[1])
        else
          skipped = node.receiver || arguments.size < 3 ? 0 : 1
          set(literal(arguments[skipped]), arguments.drop(skipped))
        end
      end

      # A string macro runs what each call of it makes of its text, as
      # `has_markdown :body` does.
      #: (Prism::CallNode, Prism::Node?) -> bool
      def expanded(node, text)
        around = @def
        made = Redefined.macro_sources(node, text, around, @macros) if text && around
        return false if made.nil?

        known([text])
        made.each { |tree, _| evaluated(tree) }
        true
      end

      # An eval of a literal is read as the text it is. Any other string is
      # code the texts do not show.
      #: (Prism::Node?) -> void
      def evaluate(argument)
        return if argument.nil? || argument.is_a?(Prism::BlockArgumentNode)

        code = literal(argument)
        parsed = Trees.parse(code) if code
        parsed&.success? ? evaluated(parsed.value) : @unknown = true
      end

      # The code has no folder of its own, and none of the text's locals
      # that a load in it may name.
      #: (Prism::Node) -> void
      def evaluated(tree)
        path, @path, program = @path, nil, @program
        read(tree, nil)
        @path = path
        @program = program
      end

      # Whether the node may give one of the names: a literal that is one, an
      # interpolated name whose parts fit one, or any other value. Which
      # values a parameter takes is asked of GivenNames alone, which looks for
      # each call that may reach the method, also in the libraries.
      # @rbs node: Prism::Node?
      # @rbs names: Array[String]
      #: (Prism::Node?, ?Array[String]) -> bool
      def runner?(node, names = RUNNERS)
        case node
        when Prism::SymbolNode, Prism::StringNode then names.include?(node.unescaped)
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode
          pattern = node.parts.map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : ".*" }.join
          names.any? { _1.match?(/\A#{pattern}\z/m) }
        else
          handed = @handed[node] unless node.nil?
          handed.nil? || handed.intersect?(names)
        end
      end

      # Whether what follows `&` may be the name of a method of RUNNERS: a
      # symbol, or a value that is no block the text shows. A method's own
      # block is what its callers gave, and each of them is read too.
      #: (Prism::Node?) -> bool
      def named_block?(node)
        case node
        when nil, Prism::LambdaNode then false
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then runner?(node)
        when Prism::CallNode then !BLOCKS.include?(node.name)
        when Prism::LocalVariableReadNode
          values = local_values(node.name, blocks: true)
          values.nil? || values.any? { named_block?(_1) }
        when Prism::OrNode then named_block?(node.left) || named_block?(node.right)
        when Prism::ConstantReadNode
          values = constant_values(node.name)
          values.empty? || values.any? { _1.nil? || named_block?(_1) }
        else true
        end
      end

      #: (Prism::Node?) -> String?
      def literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

      # The type of a literal, nil for any other value.
      # What a container holds is untyped: code may add to it, or to a copy
      # of a frozen one (`KINDS.dup << 1`), and the checker would take the
      # copy's elements for the literal's.
      #: (Prism::Node?) -> String?
      def type(node)
        case node
        when Prism::IntegerNode then "::Integer"
        when Prism::FloatNode then "::Float"
        when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then "::Symbol"
        when Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode then "::Regexp"
        when Prism::TrueNode, Prism::FalseNode then "bool"
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? type(body.body.first) : nil
        when Prism::RangeNode
          ends = [node.left, node.right].map { type(_1) }.uniq
          "::Range[#{ends.first}]" if ends.size == 1 && ends.first && !ends.first.to_s.start_with?(MADE)
        when Prism::ArrayNode then LIST
        when Prism::HashNode then TABLE
        when Prism::ConstantReadNode then settled(node.name.to_s) if @readable.include?(node.name.to_s)
        when Prism::CallNode then called(node)
        end
      end

      # The one type that every write of the name gives. A value that reads
      # its own name has none.
      #: (String) -> String?
      def settled(name)
        return @settled[name] if @settled.key?(name)

        @settled[name] = nil
        return if @reopened.include?(name) || @spelled.include?(name)

        writes = @named.fetch(name)
        around = @around
        kinds = writes.map do |write|
          @around = write.path
          type(write.value)
        end.uniq
        @around = around
        type = kinds.first
        @settled[name] = kinds.size == 1 && type&.start_with?(MADE) ? named_class(type.delete_prefix(MADE), writes) : (type if kinds.size == 1)
      end

      # The type of a list or a table with that of its elements, where the texts
      # show every element and leave the constant's value where it is
      # (ConstantElements). The keys stay untyped: a read by a key of another
      # class is no mistake, and gives nil.
      # @rbs name: String
      # @rbs type: String
      #: (String, String) -> String
      def holding(name, type)
        held = elements_under(name) or return type
        return type if held.empty?

        nothing, kinds = held.uniq.partition { _1 == "nil" }
        # A call on an element of one class or another is refused where only
        # one of them answers it, and code tells them apart in ways that the
        # checker does not follow, as by the key it read.
        return type if kinds.empty? || (kinds.size > 1 && kinds.any? { @classes.include?(_1) })

        element = kinds.size == 1 ? "#{kinds.first}#{"?" if nothing.any?}" : "(#{[*kinds, *nothing].join(" | ")})"
        type == LIST ? "::Array[#{element}]" : "::Hash[untyped, #{element}]"
      end

      # The types of the elements under a name, over every write of it, nil
      # where one is not known. A constant that reads its own name has none.
      #: (String) -> Array[String]?
      def elements_under(name)
        return unless @kept.include?(name) && !@asked.include?(name)

        @asked << name
        around = @around
        found = @named.fetch(name).map do |write|
          @around = write.path
          elements(write.value)&.map { of_class(_1, write.path) }
        end
        @around = around
        @asked.delete(name)
        all = found.include?(nil) ? [nil] : found.flatten
        all.include?(nil) ? nil : all.compact
      end

      #: (Prism::Node?) -> Array[String]?
      def elements(node)
        node = ungroup(node)
        found = nil #: Array[String?]?
        found =
          case node
          when Prism::ArrayNode then node.elements.map { element(_1) }
          when Prism::HashNode, Prism::KeywordHashNode then node.elements.map { _1.is_a?(Prism::AssocNode) ? element(_1.value) : nil }
          when Prism::ConstantReadNode then elements_under(node.name.to_s) if @readable.include?(node.name.to_s)
          when Prism::CallNode
            return literal_keys(node) if node.name == :keys && !@asked.intersect?(@copied)
            return elements(node.receiver)&.reject { _1 == "nil" } if node.name == :compact && type(node)
            return elements(node.receiver) if HANDING.fetch(type(node.receiver).to_s, []).include?(node.name) && type(node)
            return unless %i[freeze merge].include?(node.name) && node.block.nil?

            [node.receiver, *(node.arguments&.arguments || [])].flat_map { |part| part ? elements(part) || [nil] : [nil] }
          end
        found.filter_map(&:itself) unless found.nil? || found.include?(nil)
      end

      #: (Prism::CallNode) -> Array[String]?
      def literal_keys(call)
        node = ungroup(call.receiver)
        return unless node.is_a?(Prism::HashNode) && call.arguments.nil? && call.block.nil?
        return unless rubys?(["keys"]) && !@answered.call("keys", TABLES, false)

        node.elements.map do |pair|
          return unless pair.is_a?(Prism::AssocNode)
          element(pair.key) or return
        end
      end

      # The type of one element. What a class is, and the class of an object
      # that `new` makes, is what the booted app holds (of_class): here it is
      # the name that the text writes, after OF or MADE.
      #: (Prism::Node) -> String?
      def element(node)
        return "nil" if node.is_a?(Prism::NilNode)

        found = type(node) and return found
        written = Outline.written(node)
        "#{OF}#{written}" if written
      end

      # The type of an element whose class the text only names, by the one
      # class of that name that the booted app holds in the list or the table,
      # nil where it holds none or two, or where the texts have another class
      # that the name may stand for in a boot that loads them in another order.
      # @rbs element: String
      # @rbs path: String?
      #: (String, String?) -> String?
      def of_class(element, path)
        itself = element.start_with?(OF)
        return element unless itself || element.start_with?(MADE)

        written = element.delete_prefix(itself ? OF : MADE).delete_prefix("::")
        names = @elements.fetch(path.to_s) { [] }.map { itself ? _1[/\Asingleton\((.+)\)\z/, 1] : _1 }
        found = names.select { "::#{_1}".end_with?("::#{written}") }
        name = found.first
        last = written.split("::").last.to_s
        return if name.nil? || found.size > 1 || !one_class?(last)
        return if @named.fetch(last) { [] }.any? { _1.path.nil? || (_1.path != name && "::#{_1.path}".end_with?("::#{written}")) }
        return if !itself && @answered.call("new", [name], true)

        (itself ? "singleton(::#{name})" : "::#{name}").tap { @classes << _1 }
      end

      #: (Prism::Node?) -> bool
      def frozen?(node) = node.is_a?(Prism::CallNode) && node.name == :freeze && node.arguments.nil?

      # The class that the booted app held an object of under every write, where
      # the texts make one with a class of that last name and Ruby's own `new`.
      # @rbs written: String
      # @rbs writes: Array[Write]
      #: (String, Array[Write]) -> String?
      def named_class(written, writes)
        names = writes.map { |write| (path = write.path) && @held[path] }.uniq
        name = names.first
        return if name.nil? || names.size > 1 || !one_class?(written.split("::").last.to_s)

        "::#{name}" if "::#{name}".end_with?("::#{written.delete_prefix("::")}") && !@answered.call("new", [name], true)
      end

      # Whether the texts give the name to a class by class statements alone or
      # by one write of a class made there. What another write gives may turn on the
      # run, as `Pause = ENV["A"] ? ::Rest : ::Pause` does, and the booted app
      # says only what it gave there.
      # @rbs name: String
      #: (String) -> bool
      def one_class?(name)
        given = @named.fetch(name) { return true }
        return true if given.all?(&:opened)

        made = given.first&.value
        given.one? && made.is_a?(Prism::CallNode) && MAKES.include?("#{made.receiver&.slice.to_s.delete_prefix("::")}.#{made.name}")
      end

      # The name of the constant whose very value a value is.
      #: (Prism::Node?) -> String?
      def shared(node)
        case node
        when Prism::ConstantReadNode then node.name.to_s
        when Prism::CallNode then SAME.include?(node.name) ? shared(node.receiver) : nil
        end
      end

      #: (Prism::CallNode) -> String?
      def called(node)
        receiver = node.receiver
        return made(node) if node.name == :new
        return nil if receiver.nil? || node.safe_navigation?

        (given(node, receiver) unless node.block) || gathered(node, receiver)
      end

      # What a call with no block gives, where no text defines a method of the
      # name.
      # @rbs node: Prism::CallNode
      # @rbs receiver: Prism::Node
      #: (Prism::CallNode, Prism::Node) -> String?
      def given(node, receiver)
        arguments = node.arguments&.arguments || []
        name = node.name.to_s
        # Rails keeps the root as a Pathname, whatever the app sets it to.
        root = receiver.slice[/\A(?:::)?Rails\.(root|public_path)\z/, 1]
        return name == "join" && rubys?([name, root]) ? PATH : nil if root

        on = type(receiver) if rubys?([name])
        return nil if on.nil?

        if arguments.empty? then FREEZE.include?(name) ? on : GIVEN.dig(on, name)
        elsif ARITHMETIC.include?(name) then sum(name, on, type(arguments.first)) if arguments.size == 1
        elsif name == "merge" && on == TABLE && arguments.all? { hash?(_1) } then on
        end
      end

      # What a call on a text, a list, a table of keys, or a range gives, where
      # that does not turn on the values and no text defines a method of the name
      # that may answer it. A block that breaks gives another.
      # @rbs node: Prism::CallNode
      # @rbs receiver: Prism::Node
      #: (Prism::CallNode, Prism::Node) -> String?
      def gathered(node, receiver)
        of = type(receiver)
        if of == "::String"
          return node.name == :html_safe && node.arguments.nil? && node.block.nil? && !@answered.call("html_safe", TEXTS, false) ? "::ActiveSupport::SafeBuffer" : nil
        end

        owners, plain, by = case of
                            when LIST then [LISTS, LISTED, LISTED_BY]
                            when TABLE then [TABLES, KEYED, KEYED_BY]
                            when /\A::Range\[/ then [SPANS, SPANNED, SPANNED_BY]
                            end
        return nil if owners.nil? || plain.nil? || by.nil? || breaks?(node.block)

        # Passing &nil leaves the call without a block. A forwarded value
        # can be nil on a later run even when boot saw a collection.
        block = node.block
        optional = block.is_a?(Prism::BlockArgumentNode) &&
                   !block.expression.is_a?(Prism::SymbolNode) &&
                   !block.expression.is_a?(Prism::InterpolatedSymbolNode) &&
                   !block.expression.is_a?(Prism::LambdaNode)
        return nil if optional && plain[node.name] != by[node.name]

        if (!block || optional) && %i[index_with transform_keys].include?(node.name)
          return nil unless node.arguments&.arguments&.any? { supplied?(_1) }
        end

        found = (node.block ? by : plain)[node.name]
        found unless found.nil? || @answered.call(node.name.to_s, owners, false)
      end

      #: (Prism::Node?) -> Prism::Node?
      def ungroup(node)
        return node unless node.is_a?(Prism::ParenthesesNode)

        body = node.body
        ungroup(body.body.first) if body.is_a?(Prism::StatementsNode) && body.body.size == 1
      end

      #: (Prism::Node) -> bool
      def supplied?(argument)
        case argument
        when Prism::SplatNode
          list = ungroup(argument.expression)
          list.is_a?(Prism::ArrayNode) && list.elements.any? { supplied?(_1) }
        when Prism::KeywordHashNode then argument.elements.any? { supplied?(_1) }
        when Prism::AssocSplatNode
          hash = ungroup(argument.value)
          hash.is_a?(Prism::HashNode) && hash.elements.any? { supplied?(_1) }
        when Prism::ForwardingArgumentsNode then false
        else true
        end
      end

      #: (Prism::Node?) -> bool
      def breaks?(node)
        !node.nil? && (node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { breaks?(_1) })
      end

      # The class that a call of `new` makes an object of, as the text writes it,
      # or with no receiver the one whose body the call stands in.
      #: (Prism::CallNode) -> String?
      def made(node)
        receiver = node.receiver
        name = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? @around&.rpartition("::")&.first : Outline.written(receiver)
        "#{MADE}#{name}" if name && !name.empty? && !node.safe_navigation?
      end

      #: (Prism::Node) -> bool
      def hash?(node) = node.is_a?(Prism::KeywordHashNode) || type(node) == TABLE

      # What an operator gives. A number hands a Duration to the Duration, and
      # a product of two durations is left out.
      #: (String, String, String?) -> String?
      def sum(name, left, right)
        both = [left, right]
        if both.all? { NUMBERS.include?(_1) } then both.include?("::Float") ? "::Float" : "::Integer"
        elsif both.include?(DURATION) && both.all? { _1 == DURATION || NUMBERS.include?(_1) } then name == "*" && both.uniq.size == 1 ? nil : DURATION
        elsif both == [LIST, LIST] && name != "*" then LIST
        end
      end
    end
  end
end
