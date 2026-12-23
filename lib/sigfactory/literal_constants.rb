# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "prism"
require_relative "closed_world"
require_relative "folds"
require_relative "given_names"
require_relative "literal"
require_relative "outline"
require_relative "app_paths"
require_relative "own_scripts"
require_relative "redefined"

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
  # only the booted app can say (Facts#held_constants). A library's constant
  # that no class of the booted app can find counts where a text names the
  # module that holds it, or one below that, to mix it in, to inherit from
  # it, or to open it (Facts#constant_holders).
  #
  # Beside the literals it reads a few calls whose class the text settles
  # and the booted app confirms: `Mutex.new`, where `new` is Ruby's own,
  # `5.minutes` and `2.megabytes`, `"<b>".html_safe`, a path from
  # `Rails.root.join`, a read of another such constant, and a call on a
  # list, a table of keys, or a range whose result is of one class whatever
  # it holds, as `LIST.to_set` and `LIST.index_by(&:name)` are.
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
      "of that name, or mixes a module that holds one into a class of the app, but what the booted app showed, the app hands no library a value that its Ruby texts and templates do not spell and that the library " \
      "then uses as the name of a constant, as the name of a method, or as code, and a computed require loads one of the app's texts or a library's file" #: String

    # What Active Support gives a number for a time and for a size in bytes.
    TIMES = %i[second seconds minute minutes hour hours day days week weeks fortnight fortnights month months year years].freeze #: Array[Symbol]
    SIZES = %i[byte bytes kilobyte kilobytes megabyte megabytes gigabyte gigabytes terabyte terabytes petabyte petabytes exabyte exabytes].freeze #: Array[Symbol]
    # The classes that answer such a call, for a number and for a text.
    NUMBERS = %w[Integer Float Numeric Comparable Object Kernel BasicObject].freeze #: Array[String]
    TEXTS = %w[String Comparable Object Kernel BasicObject].freeze #: Array[String]
    PATHS = %w[Pathname Object Kernel BasicObject].freeze #: Array[String]
    # The classes that answer a call on a list, a table of keys, or a range.
    LISTS = %w[Array Enumerable Comparable Object Kernel BasicObject].freeze #: Array[String]
    TABLES = %w[Hash Enumerable Object Kernel BasicObject].freeze #: Array[String]
    SPANS = %w[Range Enumerable Object Kernel BasicObject].freeze #: Array[String]
    # What a call gives, whatever the values are, first with no block and then
    # with one.
    LISTED = { sort: "::Array[untyped]", uniq: "::Array[untyped]", compact: "::Array[untyped]", flatten: "::Array[untyped]", reverse: "::Array[untyped]",
               to_a: "::Array[untyped]", "+": "::Array[untyped]", "-": "::Array[untyped]", "|": "::Array[untyped]", "&": "::Array[untyped]",
               to_h: "::Hash[untyped, untyped]", index_with: "::Hash[untyped, untyped]", to_set: "::Set[untyped]", join: "::String", size: "::Integer", length: "::Integer" }.freeze #: Hash[Symbol, String]
    LISTED_BY = { map: "::Array[untyped]", collect: "::Array[untyped]", flat_map: "::Array[untyped]", filter_map: "::Array[untyped]", select: "::Array[untyped]",
                  filter: "::Array[untyped]", reject: "::Array[untyped]", sort: "::Array[untyped]", sort_by: "::Array[untyped]", uniq: "::Array[untyped]",
                  partition: "::Array[untyped]", to_h: "::Hash[untyped, untyped]", index_by: "::Hash[untyped, untyped]", index_with: "::Hash[untyped, untyped]",
                  group_by: "::Hash[untyped, untyped]" }.freeze #: Hash[Symbol, String]
    KEYED = { keys: "::Array[untyped]", values: "::Array[untyped]", to_a: "::Array[untyped]", merge: "::Hash[untyped, untyped]", invert: "::Hash[untyped, untyped]",
              slice: "::Hash[untyped, untyped]", except: "::Hash[untyped, untyped]", to_h: "::Hash[untyped, untyped]", transform_keys: "::Hash[untyped, untyped]",
              size: "::Integer", length: "::Integer" }.freeze #: Hash[Symbol, String]
    KEYED_BY = { map: "::Array[untyped]", collect: "::Array[untyped]", flat_map: "::Array[untyped]", filter_map: "::Array[untyped]", sort_by: "::Array[untyped]",
                 select: "::Hash[untyped, untyped]", filter: "::Hash[untyped, untyped]", reject: "::Hash[untyped, untyped]", merge: "::Hash[untyped, untyped]",
                 transform_keys: "::Hash[untyped, untyped]", transform_values: "::Hash[untyped, untyped]", to_h: "::Hash[untyped, untyped]" }.freeze #: Hash[Symbol, String]
    SPANNED = { to_a: "::Array[untyped]", to_set: "::Set[untyped]" }.freeze #: Hash[Symbol, String]
    SPANNED_BY = LISTED_BY.except(:uniq, :sort).freeze #: Hash[Symbol, String]
    # What the type of an object made by a class starts with, before the class
    # as the text writes it. The booted app says which class that is.
    MADE = "new " #: String

    # The methods the types of a compound literal stand on: a text that may
    # define one, on any owner or in a refinement, takes those types away.
    FREEZE = %w[freeze].freeze #: Array[String]
    ARITHMETIC = %w[+ - *].freeze #: Array[String]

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
    # The calls that ask that of each value they go through.
    SIFTERS = %i[all? any? none? one? grep grep_v].freeze #: Array[Symbol]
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
    # The module that such a text mixes in, inherits from, or opens.
    NEARING = /(?:\b(?:include|extend|prepend|class|module)\b[\s(]*|<\s*)((?:::)?[[:upper:]]\w*(?:::[[:upper:]]\w*)*)/ #: Regexp
    # The methods of FREEZE and ARITHMETIC such a text defines.
    DEFINED = /\b(?:def\s+(?:[\w:]+\.)?|alias\s+:?)(freeze\b|[-+*](?!\*))/ #: Regexp
    # The encodings whose bytes Prism, Ruby, and a search here read alike. In
    # another, a character may end in the byte of a quote or a backslash.
    EXACT = [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].freeze #: Array[Encoding]
    # The encoding the first line of a template names.
    NAMED = /\A.*?coding\s*[:=]\s*["']?([\w.-]+)/n #: Regexp

    # One write of a constant. path is its full name where the text settles
    # it: a statement of a class or module body, nested by plain names.
    # value is the node written, nil where the text does not show it.
    Write = Data.define(
      :name, #: String
      :path, #: String?
      :value #: Prism::Node?
    )

    # The type of each constant, by its path, that the texts settle.
    # templates are the texts that an engine turns into code, and others
    # those that run only where a load names their file. Of both, one that
    # Prism takes is read as Ruby, whatever its file is called, and a
    # template is searched too, as a comment of Ruby may be code there.
    # skipped are the folders whose files are in none of the three, and
    # linked says that some of the texts are run through a link.
    # @rbs texts: Hash[String, String]
    # @rbs templates: Array[String]
    # @rbs others: Array[String]
    # @rbs skipped: Array[String]
    # @rbs linked: bool
    # held has the class of the value of each constant that the booted app
    # holds, and holders the modules of libraries that hold one of the name.
    # mixed gives the last names of the modules that a text may mix into
    # anything, nil for any. answered says whether a definition of the texts
    # may answer a name on an object of one of the classes, or on the class
    # itself.
    # @rbs held: Hash[String, String]?
    # @rbs holders: Hash[String, Array[String]]
    # @rbs mixed: (^() -> Set[String]?)?
    # @rbs answered: ^(String, Array[String], bool) -> bool
    #: (Hash[String, String], ?Array[String], ?Array[String], ?skipped: Array[String], ?linked: bool, ?held: Hash[String, String]?, ?holders: Hash[String, Array[String]], ?mixed: (^() -> Set[String]?)?, ?answered: ^(String, Array[String], bool) -> bool) -> Hash[String, String]
    def self.types(texts, templates = [], others = [], skipped: [], linked: false, held: nil, holders: {}, mixed: nil, answered: ->(_, _, _) { true })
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
      reader = Reader.new(placed, unplaced.compact, skipped:, linked:, handed:, macros:, apart:)
      templates.each { reader.template(_1) }
      rest.each { reader.search(_1) }
      reader.run
      reader.types(held:, holders:, mixed:, answered:)
    end

    # Whether Ruby runs the text, whatever its file is called.
    #: (String) -> bool
    def self.ruby?(text) = Prism.parse_success?(text)

    # The tree of a Ruby text, nil where Ruby refuses the text, as it does
    # one with bytes that are no UTF-8 outside a comment, or where the text
    # names an encoding whose strings are not read here.
    #: (String) -> Prism::Node?
    def self.tree(text)
      parsed = Prism.parse(text)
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
      # @rbs @macros: Hash[Symbol, Array[Array[Prism::Node]]]
      # @rbs @apart: Set[String]
      # @rbs @started: bool
      # @rbs @near: Set[String]
      # @rbs @opened: Set[String]
      # @rbs @asked: Set[Prism::Node]
      # @rbs @within: Set[String]
      # @rbs @anywhere: bool
      # @rbs @settled: Hash[String, String?]
      # @rbs @held: Hash[String, String]?
      # @rbs @holders: Hash[String, Array[String]]
      # @rbs @mixed: (^() -> Set[String]?)?
      # @rbs @answered: ^(String, Array[String], bool) -> bool
      # @rbs @path_of: String?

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
      #: (Hash[String, Prism::Node], Array[Prism::Node], skipped: Array[String], linked: bool, handed: Hash[Prism::Node, Array[String]], macros: Hash[Symbol, Array[Array[Prism::Node]]], apart: Set[String]) -> void
      def initialize(trees, unplaced, skipped:, linked:, handed:, macros:, apart:)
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
        @spelled = Set.new(RUBYS)
        @defined = Set.new
        @writes = []
        @reopened = Set.new
        @unknown = false
        @passing = false
        @elsewhere = false
        @program = nil
        @near = Set.new
        @opened = Set.new
        @asked = Set.new.compare_by_identity
        @within = Set.new
        @anywhere = false
        @settled = {}
        @held = nil
        @holders = {}
        @mixed = nil
        @answered = ->(_, _, _) { true }
        @path_of = nil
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
        text.scan(NEARING) { @near << $1.to_s.split("::").last.to_s }
        text.scan(SPELLED) { |names| @spelled.merge([*names].compact) }
        text.scan(DEFINED) { define($1.to_s) }
      end

      # @rbs held: Hash[String, String]?
      # @rbs holders: Hash[String, Array[String]]
      # @rbs mixed: (^() -> Set[String]?)?
      # @rbs answered: ^(String, Array[String], bool) -> bool
      #: (?held: Hash[String, String]?, ?holders: Hash[String, Array[String]], ?mixed: (^() -> Set[String]?)?, ?answered: ^(String, Array[String], bool) -> bool) -> Hash[String, String]
      def types(held: nil, holders: {}, mixed: nil, answered: @answered)
        none = {} #: Hash[String, String]
        return none if @unknown || (@passing && @elsewhere)

        @held, @holders, @mixed, @answered = held, holders, mixed, answered
        @writes.group_by(&:name).each_with_object(none) do |(name, writes), found|
          type = settled(name) or next
          writes.each { |write| (path = write.path) && (held.nil? || held.key?(path)) && found[path] = type }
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
          path ? path.split("::").each { write(_1) } : write(nil)
          open(path, nesting)
          asked([node.constant_path])
          below(node.superclass) if node.is_a?(Prism::ClassNode)
          nesting = nested(nesting, path)
        when Prism::SymbolNode, Prism::StringNode, Prism::XStringNode
          spell(node.unescaped) unless @known.include?(node)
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
        when Prism::WhenNode
          known(node.conditions)
          asked(node.conditions)
        when Prism::RescueNode then asked(node.exceptions)
        when Prism::DefNode
          reopen(node.receiver)
          @passing = true if node.name == :load && supers?(node.body)
          define(node.name.to_s)
          # `__method__` and a hook hand the name on.
          @spelled << node.name.to_s
          nesting = nil
        when Prism::ProgramNode then @program = node
        when Prism::StatementsNode, Prism::ArrayNode, Prism::ParenthesesNode then nil
        when Prism::AssocNode then inline(node)
        when Prism::ConstantWriteNode
          write(node.name.to_s, node.value, nesting && !nesting.empty? ? [*nesting, node.name].join("::") : nil)
        when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
          write(node.name.to_s)
        when Prism::ConstantPathWriteNode then write(node.target.name&.to_s, node.value)
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then write(node.target.name&.to_s)
        when Prism::ConstantPathTargetNode then write(node.name&.to_s)
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          @near << node.name.to_s unless @asked.include?(node)
          asked([node.parent]) if node.is_a?(Prism::ConstantPathNode)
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

      # The one type that every write of the name gives, nil for none, and
      # while the type of the name itself is looked for.
      #: (String) -> String?
      def settled(name)
        return @settled[name] if @settled.key?(name)

        @settled[name] = nil
        writes = @writes.select { _1.name == name }
        return if writes.empty? || @reopened.include?(name) || @spelled.include?(name) || reached?(name)

        around = @path_of
        types = writes.map do |write|
          @path_of = write.path
          type(write.value)
        end.uniq
        @path_of = around
        type = types.first
        @settled[name] = type && types.size == 1 ? agreed(type, writes) : nil
      end

      # The type, where the class of each value that the booted app holds
      # agrees, with the name of the class for an object that one makes.
      # @rbs type: String
      # @rbs writes: Array[Write]
      #: (String, Array[Write]) -> String?
      def agreed(type, writes)
        held = @held
        return type.start_with?(MADE) ? nil : type unless held

        classes = writes.filter_map { |write| (path = write.path) && held[path] }.uniq
        return if classes.empty?
        return classes.all? { _1.match?(/\A(?:True|False)Class\z/) } ? type : nil if type == "bool"

        name = classes.first.to_s
        return if classes.size > 1
        return type if type.match?(/\A::#{Regexp.escape(name)}(?!\w|::)/)

        written = type.delete_prefix(MADE).delete_prefix("::")
        "::#{name}" if type.start_with?(MADE) && "::#{name}".end_with?("::#{written}") && !@answered.call("new", [name], true)
      end

      # Whether a text may bring a library's constant of the name near: it
      # opens the module that holds one, or hands on one of its last name, as
      # a class that inherits from it does.
      #: (String) -> bool
      def reached?(name)
        holders = @holders.fetch(name, []) #: Array[String]
        return false if holders.empty?

        last = holders.to_set { _1.split("::").last.to_s }
        return true if @anywhere || last.intersect?(@near) || last.intersect?(@spelled)
        return true if holders.any? { |holder| @opened.include?(holder) || @within.any? { holder.start_with?(_1) || holder.include?("::#{_1}") } }

        mixed = @mixed&.call
        mixed.nil? || last.intersect?(mixed)
      end

      # A class or module that the text opens, by its full name where the
      # classes around it settle one.
      # @rbs path: String?
      # @rbs nesting: Array[String]?
      #: (String?, Array[String]?) -> void
      def open(path, nesting)
        parts = path.to_s.delete_prefix("::").split("::")
        return @near.merge(parts) unless nesting

        around = path.to_s.start_with?("::") ? [] : nesting #: Array[String]
        parts.each_index { @opened << [*around, *parts.take(_1 + 1)].join("::") }
      end

      # A superclass that a call gives is one of the class or module it is
      # called on, as `ActiveRecord::Migration[8.1]` is, or a new one of
      # Ruby's own, or any.
      #: (Prism::Node?) -> void
      def below(node)
        return if node.nil? || node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
        return @anywhere = true unless node.is_a?(Prism::CallNode)

        name = Outline.written(node.receiver)&.delete_prefix("::")
        if name && node.name == :[]
          @near << name.split("::").last.to_s
          @within << "#{name}::"
        elsif !(%w[Struct Data].include?(name) && %i[new define].include?(node.name))
          @anywhere = true
        end
      end

      # The constants that a call or a path only asks something of. Any
      # other one is handed on, and the text no longer shows what inherits
      # from it or mixes it in.
      #: (Array[Prism::Node?]) -> void
      def asked(nodes) = @asked.merge(nodes.compact)

      # @rbs name: String?
      # @rbs value: Prism::Node?
      # @rbs path: String?
      #: (String?, ?Prism::Node?, ?String?) -> void
      def write(name, value = nil, path = nil)
        name ? @writes << Write.new(name:, path:, value:) : @unknown = true
      end

      #: (String) -> void
      def define(name)
        @defined << name
        @unknown = true if HOOKS.include?(name) || (RUNNERS.include?(name) && !ClosedWorld::METHOD_OBJECTS.include?(name.to_sym))
      end

      # A string or a symbol outside the forms this class knows.
      #: (String) -> void
      def spell(text)
        text = text.scrub
        @unknown = true if WRITERS.include?(text) || text == "ERB" || Outline::STRING_RUNNERS.include?(text)
        define(text) if FREEZE.include?(text)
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
        [*HOOKS, *FREEZE, *ARITHMETIC].each { define(_1) if runner?(name, [_1]) }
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
        asked([node.receiver]) unless GivenNames::KEEPERS.include?(node.name)
        asked(arguments) if KINDS.include?(node.name) || SIFTERS.include?(node.name)
        known(arguments) if READERS.include?(node.name) || node.receiver&.slice == "ENV"
        # Kernel and Struct in any other place may be the receiver of a load
        # or a new later, which then says no name of them.
        known([node.receiver]) if %w[Kernel ::Kernel Struct ::Struct].include?(node.receiver&.slice)
        known(arguments) if KINDS.include?(node.name)
        if EVALS.include?(node.name) then expanded(node, first) || evaluate(first)
        elsif SENDS.include?(node.name)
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
          below(first) if %w[Class ::Class].include?(node.receiver&.slice)
          # `Struct.new("Limit")` writes Struct::Limit.
          named = first.nil? || literal(first) || first.is_a?(Prism::KeywordHashNode)
          @unknown = true if %w[Struct ::Struct].include?(node.receiver&.slice) && !named
        when :using then refined if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when :load
          unless @known.include?(node) || loaded?(first)
            kernels?(node, arguments) ? @unknown = true : @elsewhere = true
          end
        when :import, :load_rakefile, :eval_gemfile
          # Rake and Bundler run the file at the path as Ruby code.
          @unknown = true unless (node.name == :import && node.receiver) || (arguments.empty? && node.block.nil?) || loaded?(first)
        when :alias_method then @unknown = true if arguments.size != 2 || runner?(arguments[1])
        when :const_get
          # The class of a computed name can turn a string into code.
          name = literal(first)
          @near << name.split("::").last.to_s if name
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
        known([node]) if [*FREEZE, *ARITHMETIC].include?(literal(node))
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
      def refined = [*FREEZE, *ARITHMETIC].each { define(_1) }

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
        parsed = Prism.parse(code) if code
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
        when Prism::ArrayNode then "::Array[untyped]"
        when Prism::HashNode then "::Hash[untyped, untyped]"
        when Prism::ConstantReadNode then settled(node.name.to_s)
        when Prism::CallNode then called(node)
        end
      end

      #: (Prism::CallNode) -> String?
      def called(node)
        receiver = node.receiver
        return made(node) if node.name == :new
        return nil if receiver.nil? || node.safe_navigation?
        return gathered(node, receiver) if node.block

        arguments = node.arguments&.arguments || []
        if node.name == :freeze && arguments.empty?
          type(receiver) if rubys?(FREEZE)
        elsif arguments.empty? && (receiver.is_a?(Prism::IntegerNode) || receiver.is_a?(Prism::FloatNode))
          return if @answered.call(node.name.to_s, NUMBERS, false)

          TIMES.include?(node.name) ? "::ActiveSupport::Duration" : (type(receiver) if SIZES.include?(node.name))
        elsif node.name == :html_safe && arguments.empty?
          "::ActiveSupport::SafeBuffer" if type(receiver) == "::String" && !@answered.call("html_safe", TEXTS, false)
        elsif node.name == :join && rooted?(receiver)
          "::Pathname" if !arguments.empty? && arguments.all? { type(_1) == "::String" } && !@answered.call("join", PATHS, false)
        elsif ARITHMETIC.include?(node.name.to_s) && rubys?([node.name.to_s]) && arguments.size == 1
          type(receiver) == "::Integer" && type(arguments.first) == "::Integer" ? "::Integer" : gathered(node, receiver)
        else gathered(node, receiver)
        end
      end

      # What a call on a list, a table of keys, or a range gives, where that
      # does not turn on the values. A block that breaks gives another.
      # @rbs node: Prism::CallNode
      # @rbs receiver: Prism::Node
      #: (Prism::CallNode, Prism::Node) -> String?
      def gathered(node, receiver)
        of = type(receiver)
        owners, plain, by = case of
                            when /\A::Array\[/ then [LISTS, LISTED, LISTED_BY]
                            when /\A::Hash\[/ then [TABLES, KEYED, KEYED_BY]
                            when /\A::Range\[/ then [SPANS, SPANNED, SPANNED_BY]
                            end
        return nil if owners.nil? || plain.nil? || by.nil? || breaks?(node.block)

        given = (node.block ? by : plain)[node.name]
        given unless given.nil? || @answered.call(node.name.to_s, owners, false)
      end

      #: (Prism::Node?) -> bool
      def breaks?(node)
        !node.nil? && (node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { breaks?(_1) })
      end

      # The class that a call of `new` makes an object of, as the text writes
      # it, or with no receiver the one whose body the call stands in.
      #: (Prism::CallNode) -> String?
      def made(node)
        receiver = node.receiver
        name = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? @path_of&.rpartition("::")&.first : Outline.written(receiver)
        "#{MADE}#{name}" if name && !name.empty? && !node.safe_navigation?
      end

      # `Rails.root` and `Rails.public_path`, which are paths.
      #: (Prism::Node) -> bool
      def rooted?(node)
        node.is_a?(Prism::CallNode) && %i[root public_path].include?(node.name) && node.arguments.nil? && node.block.nil? && !node.safe_navigation? &&
          %w[Rails ::Rails].include?(node.receiver&.slice) && @writes.none? { _1.name == "Rails" && _1.value } && !@answered.call(node.name.to_s, %w[Rails], true)
      end
    end
  end
end
