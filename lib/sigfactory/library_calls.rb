# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "classes_above"
require_relative "literal"
require_relative "closed_world"
require_relative "names/folds"
require_relative "library_values"
require_relative "trees"

module Sigfactory
  # Pure: a library's Ruby text and the names of class methods of the app,
  # and of private ones of its objects, in, the calls in it that may reach
  # one of them out, each with what it passes. GivenNames reads every caller
  # of such a method from the app's texts. A library that holds an object of
  # the class reaches the class through it, as
  # `object.class.load(rows, :last)` does, and no text of the app shows
  # that. Reflect asks this of each Ruby file of the bundle, loaded or not,
  # since a library may load one of its files at any time.
  #
  # A common name such as `load` is called everywhere, and the number of
  # arguments tells most of those calls apart: Ruby raises on a call that
  # passes more or fewer than the method takes. So a call is its arguments
  # by place, each the symbol that is written there or nil. A call by a name
  # that the library computes in whole shows nothing here. A name that is
  # written counts where a send may run it: as the argument of one, and
  # anywhere in a text that spells a send's name as a value.
  #
  # It knows Prism and nothing of gems, files, or the booted app.
  module LibraryCalls
    # What a call passes, by place: the symbol written there, or nil for any
    # other value. The whole is nil where it may pass any number.
    # @rbs!
    #   type passed = Array[String?]?

    # What a text says of its own names: the constants that it writes, nil
    # where it may write any, and the names of the defs that ask for theirs
    # with `__method__`, of the ones asked about.
    Held = Data.define(
      :constants, #: Set[Symbol]?
      :itself #: Set[String]
    )

    class Held
      # The nodes that give a local a value of another kind.
      BINDS = [Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode, Prism::BlockLocalVariableNode,
               Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode].freeze #: Array[Class]

      # A const_set counts wherever the text spells one, since the name that
      # it takes may be computed.
      # @rbs tree: Prism::Node
      # @rbs names: Array[String]
      #: (Prism::Node, Array[String]) -> Held
      def self.of(tree, names)
        itself = Set.new #: Set[String]
        sets = false
        within(tree) do |node|
          case node
          when Prism::DefNode then itself << node.name.to_s if names.include?(node.name.to_s) && within(node).any? { _1.is_a?(Prism::CallNode) && _1.name == :__method__ }
          when Prism::CallNode then sets ||= node.name == :const_set
          when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode then sets ||= LibraryCalls.spells(node, %i[const_set]).include?(:const_set)
          end
        end
        new(constants: (Redefined.assigned_constants([tree]) unless sets), itself:)
      end

      # The local that holds the block of a def, or of a block, and nothing
      # else. A binding taken there may write it, but one that a method
      # answers is another's.
      # @rbs taker: Prism::DefNode | Prism::BlockNode | Prism::LambdaNode
      #: (Prism::DefNode | Prism::BlockNode | Prism::LambdaNode) -> Array[Symbol]
      def self.block(taker)
        list = taker.parameters
        list = list.parameters if list.is_a?(Prism::BlockParametersNode)
        block = list.block if list.is_a?(Prism::ParametersNode)
        name = block.name if block.is_a?(Prism::BlockParameterNode)
        made = taker.is_a?(Prism::DefNode) ? within(taker).select { _1.is_a?(Prism::LocalVariableWriteNode) && _1.value.is_a?(Prism::LambdaNode) || lambda?(_1) } : [] #: Array[Prism::Node]
        return [] if name.nil? && made.empty?

        bound = Hash.new(0) #: Hash[Symbol, Integer]
        within(taker) do |node|
          case node
          when Prism::CallNode then return [] if node.name == :binding && !((from = node.receiver).is_a?(Prism::CallNode) && from.block.nil?)
          when Prism::SymbolNode, Prism::StringNode then return [] if node.unescaped == "binding"
          else bound[(_ = node).name] += 1 if BINDS.any? { node.is_a?(_1) } && (_ = node).name
          end
        end
        # A local that the def writes one time, with a lambda, holds it or
        # nil, and nil is no block.
        [*(name if name && bound[name].zero?), *made.map { (_ = _1).name }.select { bound[_1] == 1 }]
      end

      # Whether a node writes a local with a call of lambda or proc on code.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def self.lambda?(node)
        return false unless node.is_a?(Prism::LocalVariableWriteNode) && (made = node.value).is_a?(Prism::CallNode)

        made.receiver.nil? && made.arguments.nil? && made.block.is_a?(Prism::BlockNode) && %i[lambda proc].include?(made.name)
      end
      private_class_method :lambda?

      # @rbs tree: Prism::Node
      #: (Prism::Node) -> Enumerator[Prism::Node, void]
      #: (Prism::Node) { (Prism::Node) -> void } -> void
      def self.within(tree)
        return enum_for(:within, tree) unless block_given?

        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          yield node
        end
      end
      private_class_method :within

      # Whether a constant of this name may hold a literal of the text.
      # @rbs name: Symbol?
      #: (Symbol?) -> bool
      def constant?(name) = constants.nil? || constants.include?(name)
    end

    # Ruby's calls by a name, and Active Support's.
    SENDS = [*ClosedWorld::SENDS, *ClosedWorld::TRIES].freeze #: Array[Symbol]

    # The macros that make a method which passes on what it gets to the
    # method they name, and the calls that run the one they name on what
    # they hold. No call of the name stands in the text for either.
    PASSING = (%i[delegate def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate single_delegate def_single_delegator def_single_delegators enum_for to_enum] + Folds::NAMES).freeze #: Array[Symbol]

    # What may stand between two characters of a name: the end of a literal
    # and the next one beside it, or a line that a backslash carries on.
    CARRIED = "(?:[\"'][ \\\\\\n]+[\"']|\\\\\\n)?" #: String

    # An escape that gives several characters.
    CODEPOINTS = /\\u\{ *\h+ +\h/n #: Regexp

    # The ways a text may write a name, as a pattern: each character as it
    # is or by an escape that gives it.
    # @rbs name: String
    #: (String) -> String
    def self.spelled(name)
      name.each_char.map do |char|
        hex, octal = char.ord.to_s(16), char.ord.to_s(8)
        "(?:\\\\?#{Regexp.escape(char)}|(?i:\\\\x#{hex}|\\\\u00#{hex}|\\\\u\\{0*#{hex}\\})|\\\\#{octal})"
      end.join(CARRIED)
    end
    private_class_method :spelled

    # A call by a name written in part.
    PARTLY = /\b(?:#{Regexp.union((SENDS + ClosedWorld::METHOD_OBJECTS + PASSING).map(&:to_s)).source})[ (,]*:?"[^"\n]*#\{/n #: Regexp

    # The calls that read a constant or a class variable by a name.
    GETS = %i[const_get class_variable_get].freeze #: Array[Symbol]

    # A send of a name that a call on a constant, a global, or a class
    # variable gives, first in its arguments, also past a parenthesis, a
    # splat, or a line's end, or behind a condition. Such a value handed on
    # as a block (`each(&Owner.pick)`) is a callable in nearly every library,
    # Rails among them, and counting it as a name takes every type away.
    HELD = "(?:(?:::)?[A-Z][\\w:]*|(?:\\$|@@)\\w+)" #: String
    ANSWERS = "#{HELD}[ \\n]*(?:&?\\.|::(?=[a-z_])|\\[)" #: String
    ANSWERED = Regexp.new(
      "\\b(?:#{Regexp.union((SENDS + ClosedWorld::METHOD_OBJECTS).map(&:to_s)).source})(?:[ \\t]+|[ \\t]*\\([ \\t\\n]*)" \
      "(?:(?:[^\\n,]*[^\\w:.$@,\\n])?#{ANSWERS}|[^\\n]*\\b(?:#{Regexp.union(GETS.map(&:to_s)).source})\\b)" \
      "|\\b(?:#{Regexp.union(Folds::NAMES.map(&:to_s)).source})[ (]+(?:[^\\n]*,[ \\n]*)?#{HELD}[ \\n]*(?:&?\\.|\\[)|\\b[A-Z][\\w:]*(?:&?\\.\\w+[?!]?)+\\.to_proc\\b", Regexp::NOENCODING
    ) #: Regexp

    # A second name for a method: an alias, or a method made of the first.
    RENAMES = /\balias(?:_method)?[ (]+:?["']?(\w+[?!]?)["']?,?\s+:?["']?(\w+[?!]?)|\bdefine_method[ (]+:?["']?(\w+[?!]?)["']?\s*,([^\n]*)/n #: Regexp

    # The calls of a callable.
    CALLS = %i[call bind_call [] === yield curry].freeze #: Array[Symbol]

    # The calls that take a name and run nothing by it.
    INERT = %i[respond_to? alias_method].freeze #: Array[Symbol]

    # The calls that run or name a file.
    REQUIRES = %i[require require_relative load autoload].freeze #: Array[Symbol]

    # Where a call stands: the def that runs it, with no block between, the
    # locals that hold the blocks of what is around it, its module, whether
    # self may be a class of the app there, and the class that every self
    # there is an object of, where there is one.
    Place = Data.define(
      :method, #: Prism::DefNode?
      :blocks, #: Array[Symbol]
      :host, #: String?
      :open, #: bool
      :of #: String?
    )

    ANYWHERE = Place.new(method: nil, blocks: [], host: nil, open: true, of: nil) #: Place

    # Stands among the owners of a name for a private method of the app's
    # objects: the self of any method of a library may be such an object,
    # since a class of the app may inherit it or mix it in. The method of a
    # class is none where that class stands neither above nor below such an
    # object's (ClassesAbove).
    OBJECTS = "#" #: String

    # The calls by a name that run a public method alone. The block that Ruby
    # makes of a symbol, as `&name` does, is one more.
    PUBLIC = %i[public_send try try! public_method public_instance_method to_proc].freeze #: Array[Symbol]

    # Whether all the methods of the name are private ones of objects.
    # @rbs owners: Array[String]
    #: (Array[String]) -> bool
    def self.hidden?(owners) = owners == [OBJECTS]
    private_class_method :hidden?

    # What the calls of a text pass, by the name they may call. names gives
    # for each name the last names of the classes that define it, since a
    # constant in a library is the library's own unless it is called like
    # one of them. selves are the last names of the classes and modules
    # whose methods a class answers for itself, as Object's and Class's: in
    # the methods of any other, self is no class of the app.
    # sends are the names of a send, with the ones that the libraries give
    # it (renames), and values what may hold one of the names (LibraryValues).
    # @rbs text: String
    # @rbs names: Hash[String, Array[String]]
    # @rbs selves: Set[String]
    # @rbs sends: Array[Symbol]
    # @rbs values: LibraryValues
    # @rbs about: Array[Regexp] -- the texts to read, which many calls share
    # @rbs tables: Hash[Symbol, bool] -- the constants that hold a list or a hash (tables)
    # @rbs injectors: Set[[String, Symbol]] -- the modules with a fold's name of their own (injectors)
    # @rbs above: Hash[String, ClassesAbove::Related?] -- the classes whose objects may have the private method of the name, nil for any
    #: (String, Hash[String, Array[String]], Set[String], ?Array[Symbol], ?LibraryValues, ?Array[Regexp], ?Hash[Symbol, bool], ?Set[[String, Symbol]], ?Hash[String, ClassesAbove::Related?]) -> Hash[String, Array[passed]]
    def self.in(text, names, selves, sends = SENDS, values = LibraryValues.none(names.keys), about = about(values), tables = Hash.new, injectors = Set.new, above = {})
      found = {} #: Hash[String, Array[passed]]
      raw = text.b
      return found if names.empty? || about.none? { raw.match?(_1) }

      result = Trees.parse(text)
      # A template of a generator, which no process runs as it is.
      return found unless result.success?

      # Where the text spells the name of a send as a value, the send may
      # run anywhere, so each name that the text writes may be what runs. A
      # callable of `method` is common, as `Kernel.instance_method(:method)`,
      # and takes the name where it is called; an eval takes it in a code.
      handed = Set.new #: Set[Symbol]
      held = Held.of(result.value, names.keys)
      flow = LibraryValues::Flow.new(result.value, values) if raw.match?(about.fetch(0))
      whole = names.keys.to_h { [_1, mentions([_1])] }
      written = Set.new #: Set[String]
      calls = Set.new #: Set[String]
      codes = Set.new #: Set[[String, passed]]
      # The calls that run a method by a name that stands elsewhere, each
      # with what it passes. Any name that the text writes may be that one,
      # and so may each that a constant of another text holds, or that a
      # module answers. The last says whether it runs public methods alone.
      unwritten = [] #: Array[[Prism::Node?, Place, Array[passed], Enumerable[String], bool, Prism::Node]]

      # What the node around it settles: the name of a send that is handed
      # to one, a name that nothing runs by, and the block of a definer.
      settled = Set.new.compare_by_identity #: Set[Prism::Node]
      modules = Set.new.compare_by_identity #: Set[Prism::Node?]
      near = Set.new.compare_by_identity #: Set[Prism::Node?]
      folds = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode then modules << node.block if node.name == :class_methods && node.receiver.nil?
        when Prism::ClassNode, Prism::ModuleNode
          near.merge(own_tables(node).reject { tables[_1.name] == false })
          folds.merge(own_folds(node)) if node.is_a?(Prism::ClassNode)
        when Prism::AliasMethodNode then settled << node.new_name << node.old_name
        # An alias of the def that stands beside it.
        when Prism::StatementsNode
          own = node.body.filter_map { |each| each.name.to_s if each.is_a?(Prism::DefNode) }
          settled.merge(node.body.select { |each| own.include?(aliased(each)) })
        end
      end
      queue = [[result.value, ANYWHERE]] #: Array[[Prism::Node, Place]]
      while (node, place = queue.shift)
        # A second name of the app's own method, which another text may call,
        # where a block or the class of an object has the app's class as self.
        if (old = aliased(node)) && names.key?(old) && !settled.include?(node)
          of = (node.receiver if node.is_a?(Prism::CallNode))
          (found[old] ||= []) << nil unless place.host && (of.nil? || of.is_a?(Prism::SelfNode))
        end
        case node
        when Prism::ClassNode, Prism::ModuleNode
          host = node.name.to_s
          place = Place.new(method: nil, blocks: [], host: host, open: selves.include?(host), of: (host if node.is_a?(Prism::ClassNode)))
        # The class of an object that only the run knows.
        when Prism::SingletonClassNode then place = ANYWHERE unless node.expression.is_a?(Prism::SelfNode)
        when Prism::DefNode
          own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          place = place.with(method: node, blocks: Held.block(node), open: place.open || !own, of: (place.of if own))
        # A block may run with any object as self, but the body of a method
        # that a class or a module defines on itself has the self of a def.
        # A concern's class_methods opens a module.
        when Prism::BlockNode, Prism::LambdaNode
          blocks = place.blocks | Held.block(node)
          place = settled.include?(node) ? place.with(method: nil, blocks:) : Place.new(method: nil, blocks:, host: (place.host if modules.include?(node)), open: true, of: nil)
        when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
          written.merge(named(node, names.keys)) unless settled.include?(node)
          handed.merge(spells(node, sends)) unless settled.include?(node)
          codes.merge(names.keys.select { whole.fetch(_1).match?(node.unescaped.b) }.map { [_1, node.unescaped.b.strip == _1 ? [] : nil] }) if node.is_a?(Prism::StringNode)

        when Prism::CallNode
          folds << node if (_ = node.receiver) && constant?(node.receiver) && injectors.include?([node.receiver&.slice.to_s.delete_prefix("::"), node.name])
          settled.merge(relayed(node, sends))
          settled.merge(node.arguments&.arguments || []) if INERT.include?(node.name)
          settled << node.block if node.block && %i[define_method define_singleton_method].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          (named_by(node, sends, place) unless folds.include?(node))&.each do |by|
            may = answered?(by, tables, near) ? names.keys : flow&.names_in(by) || []
            from = by.is_a?(Prism::SplatNode) || by.is_a?(Prism::BlockArgumentNode) ? by.expression : by
            next if constant?(from) && !held.constant?((_ = from).name) && may.empty?

            # Only a send and a method object run the name on their receiver.
            on = by.equal?(sent(node, sends).last.first) && !PASSING.include?(node.name)
            shown = by.is_a?(Prism::BlockArgumentNode) || PUBLIC.include?(sent(node, sends).first)
            unwritten << [(node.receiver if on), on ? place : ANYWHERE, unwritten(node, by, sends), may, shown, by]
          end
          (node.arguments&.arguments || []).each { calls.merge(named(_1, names.keys)) } if CALLS.include?(node.name)
          called(node, names, place, sends, above).each { |name, passed| (found[name] ||= []).concat(passed) }
        end
        node.compact_child_nodes.each { queue << [_1, place] }
      end
      open = Set.new #: Set[String]
      open.merge(written) if handed.any? { sends.include?(_1) }
      open.merge(calls) unless handed.empty?
      open.merge(names.keys.select { held.itself.include?(_1) })
      open.each { (found[_1] ||= []) << nil }
      unwritten.each do |receiver, place, passed, may, shown, by|
        written.union(may).select { fits?(by, _1) }.each { (found[_1] ||= []).concat(passed) if !(shown && hidden?(names.fetch(_1))) && reaches?(receiver, names.fetch(_1), place, above[_1]) }
      end
      codes.each { |name, passed| (found[name] ||= []) << passed } if handed.any? { ClosedWorld::STRING_EVALS.include?(_1) }
      found.transform_values(&:uniq)
    end

    # The names that the texts give to a send, or to one that has such a
    # name. Any text may call by one.
    # @rbs texts: Enumerable[String]
    #: (Enumerable[String]) -> Array[Symbol]
    def self.renames(texts)
      given = Hash.new { |all, name| all[name] = [] } #: Hash[String, Array[String]]
      texts.each do |text|
        text.b.scan(RENAMES).each do |row|
          name, first, made, from = Array(row).map(&:to_s)
          [first, *from.to_s.scan(/(?<=[:"'])\w+[?!]?/n)].each { given[_1.to_s] << "#{name}#{made}" }
        end
      end
      queue = SENDS.map(&:to_s)
      found = queue.to_set
      while (name = queue.shift)
        given.fetch(name, []).each { queue << _1 if found.add?(_1) }
      end
      found.filter_map { Literal.symbol(_1) } - SENDS
    end

    # The files that a text runs by a path it writes, each with the call. One
    # it writes from its own folder counts as require_relative's.
    # @rbs text: String
    #: (String) -> Array[[Symbol, String]]
    def self.requires(text)
      found = [] #: Array[[Symbol, String]]
      return found unless text.b.match?(/\b(?:require|load|autoload)/n)

      queue = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && REQUIRES.include?(node.name)

        path = node.arguments&.arguments&.[](node.name == :autoload ? 1 : 0)
        if path.is_a?(Prism::StringNode) then found << [node.name, path.unescaped]
        elsif (beside = beside(path)) then found << [:require_relative, beside]
        end
      end
      found
    end

    # The path from the folder of the text that a node builds on `__dir__`:
    # `File.expand_path("../a", __dir__)`, `File.join(__dir__, "a")`, or
    # `"\#{__dir__}/a"`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.beside(node)
      dir = ->(each) { each.is_a?(Prism::CallNode) && each.name == :__dir__ } #: ^(Prism::Node?) -> bool
      case node
      when Prism::InterpolatedStringNode
        first, rest = node.parts
        literal(rest)&.delete_prefix("/") if node.parts.size == 2 && first.is_a?(Prism::EmbeddedStatementsNode) && dir.(first.statements&.body&.first)
      when Prism::CallNode
        parts = node.arguments&.arguments || []
        parts = parts.rotate(-1) if node.name == :expand_path
        words = parts.drop(1).map { literal(_1) }
        words.compact.join("/") if %i[expand_path join].include?(node.name) && dir.(parts.first) && words.any? && words.all?
      end
    end
    private_class_method :beside

    # Whether a name written in part can be the name.
    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def self.partly?(node, name)
      return false unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

      # `"s#{strvars.size + 1}"` ends with a number.
      return false if name !~ /\d/ && node.parts.any? { counted?(_1) }

      head, tail = [node.parts.first, node.parts.last].map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : "" }
      !"#{head}#{tail}".empty? && name.match?(/\A#{head}.*#{tail}\z/m)
    end
    private_class_method :partly?

    # Whether an interpolation is a sum with a size in it, which is written
    # with digits. A size alone may be any object's own.
    # @rbs part: Prism::Node
    #: (Prism::Node) -> bool
    def self.counted?(part)
      return false unless part.is_a?(Prism::EmbeddedStatementsNode)

      sum = part.statements&.body || [] #: Array[Prism::Node]
      return false unless sum.size == 1 && (call = sum.first).is_a?(Prism::CallNode) && %i[+ -].include?(call.name)

      size = call.receiver
      by = call.arguments&.arguments&.first
      size.is_a?(Prism::CallNode) && %i[size length count].include?(size.name) && size.arguments.nil? && by.is_a?(Prism::IntegerNode)
    end
    private_class_method :counted?

    # The texts that may call by one of the names: first the ones that read
    # what may hold one, then the rest.
    # @rbs values: LibraryValues
    #: (LibraryValues) -> Array[Regexp]
    def self.about(values) = [values.read, spelling(values.names), PARTLY, ANSWERED]

    # What the texts of the libraries say whatever names are asked about: the
    # names they give a send (renames), the constants that hold a list or a
    # hash (tables), the modules with a fold's name of their own (injectors),
    # and which texts, by their place, may call by a name that stands
    # elsewhere.
    Shared = Data.define(
      :renames, #: Array[Symbol]
      :tables, #: Hash[Symbol, bool]
      :injectors, #: Set[[String, Symbol]]
      :open #: Array[Integer]
    )

    class Shared
      # From what `kept` gave, as JSON gives it back.
      # @rbs row: Hash[String, untyped]
      #: (Hash[String, untyped]) -> Shared
      def self.from(row)
        injectors = row.fetch("injectors").to_set { |path, name| [path, name.to_sym] } #: Set[[String, Symbol]]
        new(renames: row.fetch("renames").map(&:to_sym), tables: row.fetch("tables").transform_keys(&:to_sym), injectors:, open: row.fetch("open"))
      end

      #: () -> Hash[String, untyped]
      def kept = { "renames" => renames.map(&:to_s), "tables" => tables.transform_keys(&:to_s), "injectors" => injectors.map { |path, name| [path, name.to_s] }, "open" => open }
    end

    # @rbs texts: Array[String]
    #: (Array[String]) -> Shared
    def self.shared(texts)
      open = SideBySide.read(texts.each_with_index.to_a) do |part|
        part.filter_map { |text, index| index if (raw = text.b).match?(PARTLY) || raw.match?(ANSWERED) }
      end
      Shared.new(renames: renames(texts), tables: tables(texts), injectors: injectors(texts), open: open.flatten.sort)
    end

    # The texts whose literals may spell one of the names: whole, by escapes,
    # or in part, as `"lo\#{x}"` does.
    # @rbs names: Array[String]
    #: (Array[String]) -> Regexp
    def self.spelling(names)
      heads, tails = names.flat_map { |name| (1..name.size).map { [name[0, _1], name[-_1, _1]] } }.transpose.map { |parts| Regexp.union(parts.map(&:to_s).uniq).source }
      Regexp.union(mentions(names), CODEPOINTS, Regexp.new("(?<![a-zA-Z0-9_])(?:#{heads})#\\{|\\}(?:#{tails})(?![a-zA-Z0-9_])".b, Regexp::NOENCODING))
    end

    # @rbs names: Array[String]
    #: (Array[String]) -> Regexp
    def self.mentions(names) = Regexp.new("(?<![a-zA-Z0-9_])(?:#{names.map { spelled(_1) }.join("|")})(?![a-zA-Z0-9_])".b, Regexp::NOENCODING)


    # The method that a node gives a second name, nil where it is no alias.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.aliased(node)
      case node
      when Prism::AliasMethodNode then literal(node.old_name)
      when Prism::CallNode then literal(node.arguments&.arguments&.last) if node.name == :alias_method
      end
    end
    private_class_method :aliased

    # What one call passes to each of the names that it may call.
    # @rbs node: Prism::CallNode
    # @rbs names: Hash[String, Array[String]]
    # @rbs place: Place
    # @rbs sends: Array[Symbol]
    # @rbs above: Hash[String, ClassesAbove::Related?]
    #: (Prism::CallNode, Hash[String, Array[String]], Place, Array[Symbol], Hash[String, ClassesAbove::Related?]) -> Hash[String, Array[passed]]
    def self.called(node, names, place, sends, above)
      call, arguments = sent(node, sends)
      found = {} #: Hash[String, Array[passed]]
      # Each element of what the call yields, with the rest as arguments.
      block = node.block
      named(block.expression, names.keys).each { found[_1] = [nil] unless hidden?(names.fetch(_1)) } if block.is_a?(Prism::BlockArgumentNode)
      reached = ->(name) { !(PUBLIC.include?(call) && hidden?(names.fetch(name))) && reaches?(node.receiver, names.fetch(name), place, above[name]) } #: ^(String) -> bool
      if ClosedWorld::STRING_EVALS.include?(call)
        code = arguments.map(&:slice).join("\n").b
        names.each_key { found[_1] = [nil] if code.match?(mentions([_1])) }
      elsif ClosedWorld::METHOD_OBJECTS.include?(call) then named(arguments.first, names.keys).each { found[_1] = [nil] if reached.(_1) }
      elsif sends.include?(call)
        named(arguments.first, names.keys).each { found[_1] = passed(arguments.drop(1), nil) if reached.(_1) }
        # What the first one gives may be a send, which takes the name next.
        arguments.drop(1).flat_map { named(_1, names.keys) }.each { found[_1] = [nil] if reached.(_1) } if computed?(arguments.first)

      elsif PASSING.include?(call) then arguments.flat_map { named(_1, names.keys) }.each { found[_1] = [nil] }
      elsif call == :to_proc then named(node.receiver, names.keys).each { found[_1] = [nil] unless hidden?(names.fetch(_1)) }
      # Ruby lets no code call a private method on another object.
      elsif names.key?(name = call.to_s) && reached.(name) && (own?(node.receiver) || !hidden?(names.fetch(name)))
        method = place.method
        found[name] = passed(arguments, (method if method&.name == call))
      end
      found
    end
    private_class_method :called

    # The call that a node makes: `send(:public_send, :load, row)` calls load
    # with row, as `public_send(:load, row)` does.
    # @rbs node: Prism::CallNode
    # @rbs sends: Array[Symbol]
    #: (Prism::CallNode, Array[Symbol]) -> [Symbol, Array[Prism::Node]]
    def self.sent(node, sends)
      call = node.name
      arguments = unpacked(node.arguments&.arguments || [])
      while sends.include?(call) && (inner = by_name(arguments.first, sends))
        call = inner
        arguments = arguments.drop(1)
      end
      [call, arguments]
    end
    private_class_method :sent

    # The names of sends that a call hands to a send, one to the next.
    # @rbs node: Prism::CallNode
    # @rbs sends: Array[Symbol]
    #: (Prism::CallNode, Array[Symbol]) -> Array[Prism::Node]
    def self.relayed(node, sends)
      arguments = unpacked(node.arguments&.arguments || [])
      arguments.first(arguments.size - sent(node, sends).last.size)
    end
    private_class_method :relayed

    # The nodes that give a call the name of what it runs, where it does not
    # write that name.
    # @rbs node: Prism::CallNode
    # @rbs sends: Array[Symbol]
    # @rbs place: Place
    #: (Prism::CallNode, Array[Symbol], Place) -> Array[Prism::Node]
    def self.named_by(node, sends, place)
      block = node.block
      call, arguments = sent(node, sends)
      given = if sends.include?(call) || ClosedWorld::METHOD_OBJECTS.include?(call) then [arguments.first]
              elsif Folds::NAMES.include?(call) then Folds.names(arguments, block)
              elsif PASSING.include?(call) then block ? [] : arguments
              else [(node.receiver if call == :to_proc && node.receiver && !callable?(node.receiver, place))]
              end #: Array[Prism::Node?]
      given += [block] if block.is_a?(Prism::BlockArgumentNode) && (each = block.expression) && !callable?(each, place)
      given.filter_map do |each|
        by = each.is_a?(Prism::SplatNode) || each.is_a?(Prism::BlockArgumentNode) ? each.expression : each
        each unless by.nil? || by.is_a?(Prism::KeywordHashNode) || !computed?(by) || (by.is_a?(Prism::CallNode) && by.name == :__method__)
      end
    end
    private_class_method :named_by

    # What a call passes to the method that the node by names.
    # @rbs node: Prism::CallNode
    # @rbs by: Prism::Node
    # @rbs sends: Array[Symbol]
    #: (Prism::CallNode, Prism::Node, Array[Symbol]) -> Array[passed]
    def self.unwritten(node, by, sends)
      call, arguments = sent(node, sends)
      # A list may hold more than the name.
      return [nil] if by.is_a?(Prism::BlockArgumentNode) || by.is_a?(Prism::SplatNode)
      # A fold hands the method one element, or, where the name is a send's,
      # calls by the element with nothing.
      return FOLDED if Folds::NAMES.include?(call)

      sends.include?(call) ? passed(arguments.drop(1), nil) : [nil]
    end
    private_class_method :unwritten

    FOLDED = [
      [], #: passed
      [nil]
    ].freeze #: Array[passed]

    # Whether the calls that give the name which a call sends start at a
    # constant, a global, or a class variable, as in `x.send(Actions.default)`
    # and `x.send(VIA[:rows].call)`. Each text of the libraries may write what
    # it holds, so no text shows which name that is. An element of a list or a
    # hash is what some text puts there, which LibraryValues follows as it
    # does the constant itself.
    # @rbs by: Prism::Node?
    # @rbs tables: Hash[Symbol, bool]
    # @rbs near: Set[Prism::Node?] -- the reads of the lists and hashes of the class around them
    #: (Prism::Node?, ?Hash[Symbol, bool], ?Set[Prism::Node?]) -> bool
    def self.answered?(by, tables = Hash.new, near = Set.new)
      case by
      when Prism::CallNode
        from = by.receiver
        return false if ELEMENTS.include?(by.name) && by.block.nil? && (by.arguments&.arguments || []).drop(1).all? { stands?(_1) } && constant?(from) && (near.include?(from) || tables[(_ = from).name])

        GETS.include?(by.name) || (!from.nil? && (LibraryValues::WIDE.any? { from.is_a?(_1) } || answered?(from)))
      when Prism::SplatNode then answered?(by.expression, tables, near)
      when Prism::DefNode, Prism::LambdaNode, Prism::BlockArgumentNode, nil then false
      # A choice, a parenthesis, or a string made of it gives it on.
      else by.compact_child_nodes.any? { answered?(_1, tables, near) }
      end
    end
    private_class_method :answered?

    # The bare reads, in the body of a class or a module, of each constant
    # that the body itself gives a list or a hash and nothing else. Ruby
    # finds that one before any other of the name, but in a class or a module
    # inside, which may have its own.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    #: (Prism::ClassNode | Prism::ModuleNode) -> Array[Prism::ConstantReadNode]
    def self.own_tables(node)
      body = node.body
      return [] unless body.is_a?(Prism::StatementsNode)

      writes = body.body.filter_map { _1 if _1.is_a?(Prism::ConstantWriteNode) }
      own = writes.group_by { _1.name }.select { |_, rows| rows.size == 1 && table?(rows.fetch(0).value) }
      return [] if own.empty?

      nodes = body.body.dup #: Array[Prism::Node]
      nodes.each { |each| nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::ClassNode) || each.is_a?(Prism::ModuleNode) || each.is_a?(Prism::SingletonClassNode) }
      nodes.filter_map { _1 if _1.is_a?(Prism::ConstantReadNode) && own.key?(_1.name) }
    end
    private_class_method :own_tables

    # A fold's name called on a constant, as `Rails::Injector.inject(entry)`.
    INJECTED = /((?:[A-Z]\w*::)*[A-Z]\w*)[ \n]*&?\.(?:#{Regexp.union(Folds::NAMES.map(&:to_s)).source})\b/n #: Regexp

    FOLDS = Folds::NAMES.map(&:to_s).freeze #: Array[String]

    # The modules and classes, by the paths that calls write, that define an
    # `inject` or a `reduce` of their own for themselves. A call on one is no
    # fold. Each module of the texts that a path can name has to define it,
    # and no text may give the constant another value.
    # @rbs texts: Enumerable[String]
    #: (Enumerable[String]) -> Set[[String, Symbol]]
    def self.injectors(texts)
      asked = Set.new #: Set[String]
      # A piece of a text is found many times faster than the pattern.
      texts.each do |text|
        raw = text.b
        raw.scan(INJECTED) { asked << Regexp.last_match(1).to_s } if FOLDS.any? { raw.include?(_1) }
      end
      return Set.new if asked.empty?

      about = Regexp.new("\\b(?:#{asked.map { _1.split("::").last.to_s }.uniq.join("|")})\\b", Regexp::NOENCODING)
      own = Hash.new { |all, name| all[name] = Set.new } #: Hash[String, Set[Symbol]]
      written = Set.new #: Set[String]
      texts.each do |text|
        next unless text.b.match?(about)

        nodes = [[Trees.parse(text).value, ""]] #: Array[[Prism::Node, String]]
        nodes.each do |node, inside|
          case node
          when Prism::ClassNode, Prism::ModuleNode
            inside = "#{inside}::#{node.constant_path.slice.delete_prefix("::")}"
            own[inside].merge(own_singletons(node.body))
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then written << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then written << node.target.name.to_s
          end
          node.compact_child_nodes.each { nodes << [_1, inside] }
        end
      end
      asked.reject { written.include?(_1.split("::").last.to_s) }.flat_map do |path|
        named = own.select { |name, _| name.end_with?("::#{path}") }.values
        Folds::NAMES.select { |name| named.any? && named.all? { _1.include?(name) } }.map { [path, _1] } #: Array[[String, Symbol]]
      end.to_set
    end

    # The defs of the body of a class or a module that are its own object's.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Array[Symbol]
    def self.own_singletons(body)
      return [] unless body.is_a?(Prism::StatementsNode)

      body.body.flat_map do |node|
        case node
        when Prism::DefNode then node.receiver.is_a?(Prism::SelfNode) ? [node.name] : []
        when Prism::SingletonClassNode
          inner = node.body
          node.expression.is_a?(Prism::SelfNode) && inner.is_a?(Prism::StatementsNode) ? inner.body.filter_map { _1.name if _1.is_a?(Prism::DefNode) && _1.receiver.nil? } : []
        else []
        end
      end
    end
    private_class_method :own_singletons

    # The calls of an `inject` or a `reduce` that the class defines itself,
    # on an object that a method of the class made there with its own `new`,
    # as Bundler's injector is. Such a call is no fold.
    # @rbs node: Prism::ClassNode
    #: (Prism::ClassNode) -> Array[Prism::Node]
    def self.own_folds(node)
      body = node.body
      return [] unless body.is_a?(Prism::StatementsNode)

      defs = body.body.filter_map { _1 if _1.is_a?(Prism::DefNode) }
      own, on_class = defs.partition { _1.receiver.nil? }
      names = own.map(&:name) & Folds::NAMES
      return [] if names.empty? || on_class.any? { _1.name == :new }

      on_class.select { _1.receiver.is_a?(Prism::SelfNode) }.flat_map do |method|
        nodes = [method.body].compact #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        made = nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableWriteNode) && _1.value.is_a?(Prism::CallNode) && _1.value.name == :new && _1.value.receiver.nil? && _1.value.block.nil? }
        nodes.select do |call|
          on = call.receiver if call.is_a?(Prism::CallNode) && names.include?(call.name)
          on.is_a?(Prism::LocalVariableReadNode) && made.include?(on.name) && GivenNames.bindings(method, on.name) == 1
        end
      end
    end
    private_class_method :own_folds

    # Whether the name that a send takes can be this one. A string with a
    # value in it says what stands around the value: `"#{pragma}="` is no
    # name without the sign.
    # @rbs by: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.fits?(by, name)
      return true unless by.is_a?(Prism::InterpolatedStringNode) || by.is_a?(Prism::InterpolatedSymbolNode)

      name.match?(/\A#{by.parts.map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : ".*" }.join}\z/m)
    end
    private_class_method :fits?

    # The calls that give an element of a list or a hash.
    ELEMENTS = %i[[] fetch].freeze #: Array[Symbol]

    # A send of an element of a constant.
    TAKEN = /\b(?:#{Regexp.union((SENDS + ClosedWorld::METHOD_OBJECTS).map(&:to_s)).source})[ (]+(?:::)?(?:[A-Z]\w*::)*([A-Z]\w*)(?:\[|&?\.fetch\b)/n #: Regexp

    # The calls on a list or a hash that put nothing in it.
    READS = %i[[] fetch dig key key? value? keys values values_at include? has_key? has_value? member? index invert each each_key each_value each_pair each_with_index
               map flat_map filter_map to_h to_a select reject find any? all? none? sort size length count empty? first last freeze frozen? dup slice except
               == != ! nil? is_a? hash inspect to_s].to_set.freeze #: Set[Symbol]

    # The constants, by their last names, of which some text sends an element
    # and that each text that writes one gives a list or a hash of names that
    # stand there. A name that is a class or a module somewhere is left out,
    # since a class can answer `[]` with anything. It is false where a text
    # may put a name in that it computes, whichever constant it means: by a
    # call on the constant, or on another name for it, as `OPTIONS = DEFAULT`
    # and `def self.options = DEFAULT` give, where a write does not freeze it.
    # @rbs texts: Enumerable[String]
    #: (Enumerable[String]) -> Hash[Symbol, bool]
    def self.tables(texts)
      asked = Set.new #: Set[String]
      texts.each { |text| text.b.scan(TAKEN) { asked << Regexp.last_match(1).to_s } }
      return Hash.new if asked.empty?

      about = Regexp.new("\\b(?:#{asked.map { Regexp.escape(_1) }.join("|")})\\b", Regexp::NOENCODING)
      written = Hash.new { |all, name| all[name] = [] } #: Hash[Symbol, Array[bool]]
      filled = Set.new #: Set[Symbol]
      given = Set.new #: Set[Symbol]
      loose = Set.new #: Set[Symbol]
      texts.each do |text|
        next unless text.b.match?(about)

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        listed = nil #: Set[Prism::Node]?
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          given.merge(handed_on(node))
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode
            name = (node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) ? node.name : node.target.name).to_s.to_sym
            value = node.value
            written[name] << table?(value)
            loose << name unless value.is_a?(Prism::CallNode) && value.name == :freeze
          when Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode then written[node.name] << false
          when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then written[node.name.to_s.to_sym] << false
          when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
            filled << (_ = node.receiver).name if constant?(node.receiver)
          when Prism::CallNode
            next if !constant?(node.receiver) || READS.include?(node.name)

            own = (listed ||= listed_names(nodes.fetch(0)))
            filled << (_ = node.receiver).name unless node.block.nil? && (node.arguments&.arguments || []).last(node.name == :[]= ? 1 : 9).all? { stands?(_1, own) }
          end
        end
      end
      filled.merge(given & loose)
      asked.map(&:to_sym).select { filled.include?(_1) || written.fetch(_1, [false]).all? }.to_h { [_1, !filled.include?(_1)] }
    end

    # The constants that a node gives on as they are: every part of it that is
    # one, but the receiver of a call and the first part of a path.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def self.handed_on(node)
      return [] if node.is_a?(Prism::ConstantPathNode)

      kept = node.receiver if node.is_a?(Prism::CallNode)
      node.compact_child_nodes.filter_map { (_ = _1).name if constant?(_1) && !_1.equal?(kept) }
    end
    private_class_method :handed_on

    # The reads, in the block of `instance_methods(false).each` that a class
    # of the library runs on itself, of the name the block is handed. The
    # class defines that method, so it is none of the app's.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[Prism::Node]
    def self.listed_names(tree)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name == :each && (block = node.block).is_a?(Prism::BlockNode) && (list = node.receiver).is_a?(Prism::CallNode)
        next unless %i[instance_methods private_instance_methods].include?(list.name) && list.receiver.nil? && list.arguments&.arguments&.first.is_a?(Prism::FalseNode)

        inside = [block] #: Array[Prism::Node]
        inside.each { inside.concat(_1.compact_child_nodes) }
        name = block.parameters&.then { _1.is_a?(Prism::BlockParametersNode) ? _1.parameters&.requireds&.first : nil }
        next unless name.is_a?(Prism::RequiredParameterNode)

        reads, others = inside.select { (_ = _1).respond_to?(:name) && !_1.is_a?(Prism::CallNode) && (_ = _1).name == name.name && _1 != name }.partition { _1.is_a?(Prism::LocalVariableReadNode) }
        found.merge(reads) if others.empty?
      end
      found
    end
    private_class_method :listed_names

    # Whether a value is a list or a hash whose names all stand in the text.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.table?(node)
      case node
      when Prism::HashNode, Prism::ArrayNode then stands?(node)
      when Prism::CallNode
        if %i[freeze compare_by_identity].include?(node.name) then (from = node.receiver) ? table?(from) : false
        else node.name == :new && spelling_table?(node)
        end
      else false
      end
    end
    private_class_method :table?

    # Whether a value stands in the text, so that LibraryValues reads each name
    # it holds. A call may put one together, as `["lo", "ad"].join` does, and
    # a local may hold what such a call gives.
    # @rbs node: Prism::Node
    # @rbs listed: Set[Prism::Node] -- the reads that give a method of the library's class (listed_names)
    #: (Prism::Node, ?Set[Prism::Node]) -> bool
    def self.stands?(node, listed = Set.new)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode, Prism::LambdaNode then true
      when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode then node.elements.all? { stands?(_1, listed) }
      when Prism::AssocNode then stands?(node.value, listed)
      when Prism::ParenthesesNode then (body = node.body).is_a?(Prism::StatementsNode) && body.body.size == 1 && stands?(body.body.fetch(0), listed)
      when Prism::LocalVariableReadNode then listed.include?(node)
      when Prism::CallNode then %i[freeze to_sym to_s].include?(node.name) && node.arguments.nil? && (from = node.receiver) ? stands?(from, listed) : false
      else false
      end
    end
    private_class_method :stands?

    # Whether the call makes a hash that fills itself with names whose text
    # stands there, as `Hash.new { |all, type| all[type] = :"on_#{type}" }`
    # does. What else a text puts in one is read as for a hash written out.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.spelling_table?(node)
      block = node.block
      return false unless (_ = node.receiver).is_a?(Prism::ConstantReadNode) && (_ = node.receiver).name == :Hash && node.arguments.nil? && block.is_a?(Prism::BlockNode)

      body = block.body
      write = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.size == 1
      return false unless write.is_a?(Prism::CallNode) && write.name == :[]=

      value = write.arguments&.arguments&.last
      [Prism::SymbolNode, Prism::InterpolatedSymbolNode, Prism::StringNode, Prism::InterpolatedStringNode].any? { value.is_a?(_1) }
    end
    private_class_method :spelling_table?

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # Whether a block argument is a callable: one that its text makes, or
    # the block that a def takes.
    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Place) -> bool
    def self.callable?(node, place)
      case node
      when Prism::LambdaNode, Prism::NilNode then true
      when Prism::LocalVariableReadNode then place.blocks.include?(node.name)
      when Prism::CallNode then ClosedWorld::METHOD_OBJECTS.include?(node.name) ? !node.arguments.nil? : %i[proc lambda].include?(node.name) && !node.block.nil?
      else false
      end
    end
    private_class_method :callable?

    # Whether a name is computed in whole: no part of it is written.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.computed?(node)
      return literal(node).nil? unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

      node.parts.none?(Prism::StringNode)
    end
    private_class_method :computed?

    # The sends whose name a literal may give. One written in part says so
    # by two letters, since many texts put a `_` beside a value.
    # @rbs node: Prism::Node
    # @rbs sends: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> Array[Symbol]
    def self.spells(node, sends)
      name = by_name(node, sends)
      return [name] if name
      return [] if literal(node) || !node.slice.gsub(/\#\{.*\}/m, "").match?(/[a-z]{2}/)

      sends.select { partly?(node, _1.to_s) }
    end

    # The call that a node spells, where that one runs what it is given.
    # @rbs node: Prism::Node?
    # @rbs sends: Array[Symbol]
    #: (Prism::Node?, Array[Symbol]) -> Symbol?
    def self.by_name(node, sends)
      name = literal(node) or return
      symbol = Literal.symbol(name)
      symbol if sends.include?(symbol) || ClosedWorld::METHOD_OBJECTS.include?(symbol) || ClosedWorld::STRING_EVALS.include?(symbol)
    end
    private_class_method :by_name

    # The asked names that a node may spell.
    # @rbs node: Prism::Node?
    # @rbs names: Array[String]
    #: (Prism::Node?, Array[String]) -> Array[String]
    def self.named(node, names)
      name = literal(node)
      name ? names & [name] : names.select { partly?(node, _1) }
    end


    # The arguments with each list that a splat writes out in its place.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Prism::Node]
    def self.unpacked(arguments)
      arguments.flat_map { |each| each.is_a?(Prism::SplatNode) && (list = each.expression).is_a?(Prism::ArrayNode) ? unpacked(list.elements) : [each] }
    end
    private_class_method :unpacked

    # Whether a call runs on the self around it.
    # @rbs receiver: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.own?(receiver) = receiver.nil? || receiver.is_a?(Prism::SelfNode)
    private_class_method :own?

    # Whether a receiver may be a class of the app, or an object that has a
    # private method of the name.
    # @rbs receiver: Prism::Node?
    # @rbs owners: Array[String]
    # @rbs place: Place
    # @rbs above: ClassesAbove::Related?
    #: (Prism::Node?, Array[String], Place, ClassesAbove::Related?) -> bool
    def self.reaches?(receiver, owners, place, above)
      case receiver
      when nil, Prism::SelfNode then place.open || (owners.include?(OBJECTS) && (above.nil? || (of = place.of).nil? || above.include?(of)))
      when Prism::ConstantReadNode, Prism::ConstantPathNode then owners.include?(receiver.name.to_s)
      else true
      end
    end
    private_class_method :reaches?

    # What these arguments pass. Keywords are one more where the method
    # takes none. A def that hands on what it got under its own name passes
    # what its caller did, and that call is read where it stands.
    # @rbs arguments: Array[Prism::Node]
    # @rbs relay: Prism::DefNode?
    #: (Array[Prism::Node], Prism::DefNode?) -> Array[passed]
    def self.passed(arguments, relay)
      if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        return relay && hands_on?(relay, arguments) ? [] : [nil]
      end

      # Only a symbol stays the name that is written, as in GivenNames.
      single = arguments.reject { _1.is_a?(Prism::KeywordHashNode) }.map { _1.is_a?(Prism::SymbolNode) ? Literal.symbol(_1.unescaped)&.to_s : nil }
      single.size == arguments.size ? [single] : [single, [*single, nil]]
    end
    private_class_method :passed

    # Whether a def passes on what it takes: each of its required ones, the
    # rest as it got it, and its keywords.
    # @rbs method: Prism::DefNode
    # @rbs arguments: Array[Prism::Node]
    #: (Prism::DefNode, Array[Prism::Node]) -> bool
    def self.hands_on?(method, arguments)
      taken = method.parameters or return false
      return false unless taken.optionals.empty? && taken.posts.empty? && taken.keywords.empty?

      keywords, others = arguments.partition { _1.is_a?(Prism::KeywordHashNode) }
      return false unless keywords.all? { |node| (_ = node).elements.all? { _1.is_a?(Prism::AssocSplatNode) } }

      rest, single = others.partition { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      return false unless rest.size == 1 && single.size == taken.requireds.size && single.zip(taken.requireds).all? { |value, own| value.is_a?(Prism::LocalVariableReadNode) && own.is_a?(Prism::RequiredParameterNode) && value.name == own.name }
      return taken.keyword_rest.is_a?(Prism::ForwardingParameterNode) if rest.first.is_a?(Prism::ForwardingArgumentsNode)
      return false unless (kept = taken.rest).is_a?(Prism::RestParameterNode)

      value = (_ = rest.first).expression #: Prism::Node?
      return kept.name.nil? if value.nil?

      # A rest that is read elsewhere too may be changed before it goes on.
      value.is_a?(Prism::LocalVariableReadNode) && value.name == kept.name && reads(method.body, value.name) == 1
    end
    private_class_method :hands_on?

    # How often a body reads or writes a local.
    # @rbs body: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> Integer
    def self.reads(body, name)
      queue = [body].compact #: Array[Prism::Node]
      count = 0
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        count += 1 if node.class.name.to_s.include?("LocalVariable") && (_ = node).name == name
      end
      count
    end
    private_class_method :reads

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil
    private_class_method :literal
  end
end
