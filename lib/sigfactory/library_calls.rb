# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "classes_above"
require_relative "literal"
require_relative "closed_world"
require_relative "folds"
require_relative "library_values"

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
        return [] if name.nil?

        written = within(taker).any? do |node|
          case node
          when Prism::CallNode then node.name == :binding && !((from = node.receiver).is_a?(Prism::CallNode) && from.block.nil?)
          when Prism::SymbolNode, Prism::StringNode then node.unescaped == "binding"
          else BINDS.any? { node.is_a?(_1) } && (_ = node).name == name
          end
        end
        written ? [] : [name]
      end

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
    PASSING = (%i[delegate def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate enum_for to_enum] + Folds::NAMES).freeze #: Array[Symbol]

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
      "\\b(?:#{Regexp.union((SENDS + ClosedWorld::METHOD_OBJECTS + Folds::NAMES).map(&:to_s)).source})(?:[ \\t]+|[ \\t]*\\([ \\t\\n]*)" \
      "(?:(?:[^\\n,]*[^\\w:.$@,\\n])?#{ANSWERS}|[^\\n]*\\b(?:#{Regexp.union(GETS.map(&:to_s)).source})\\b)|\\b[A-Z][\\w:]*(?:&?\\.\\w+[?!]?)+\\.to_proc\\b", Regexp::NOENCODING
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
    # @rbs above: Hash[String, ClassesAbove::Related?] -- the classes whose objects may have the private method of the name, nil for any
    #: (String, Hash[String, Array[String]], Set[String], ?Array[Symbol], ?LibraryValues, ?Array[Regexp], ?Hash[String, ClassesAbove::Related?]) -> Hash[String, Array[passed]]
    def self.in(text, names, selves, sends = SENDS, values = LibraryValues.none(names.keys), about = about(values), above = {})
      found = {} #: Hash[String, Array[passed]]
      raw = text.b
      return found if names.empty? || about.none? { raw.match?(_1) }

      result = Prism.parse(text)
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
      unwritten = [] #: Array[[Prism::Node?, Place, Array[passed], Enumerable[String], bool]]

      # What the node around it settles: the name of a send that is handed
      # to one, a name that nothing runs by, and the block of a definer.
      settled = Set.new.compare_by_identity #: Set[Prism::Node]
      # A text that defines an `inject` of its own calls that one.
      folds = Folds::NAMES.dup #: Array[Symbol]
      modules = Set.new.compare_by_identity #: Set[Prism::Node?]
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::DefNode then folds.delete(node.name)
        when Prism::CallNode then modules << node.block if node.name == :class_methods && node.receiver.nil?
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
          of = node.receiver if node.is_a?(Prism::CallNode)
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
          codes.merge(names.keys.select { whole.fetch(_1).match?(node.unescaped.b) }.map { [_1, node.unescaped.strip == _1 ? [] : nil] }) if node.is_a?(Prism::StringNode)

        when Prism::CallNode
          settled.merge(relayed(node, sends))
          settled.merge(node.arguments&.arguments || []) if INERT.include?(node.name)
          settled << node.block if node.block && %i[define_method define_singleton_method].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          named_by(node, sends, place).each do |by|
            may = answered?(by) && (!Folds::NAMES.include?(node.name) || folds.include?(node.name)) ? names.keys : flow&.names_in(by) || []
            from = by.is_a?(Prism::SplatNode) || by.is_a?(Prism::BlockArgumentNode) ? by.expression : by
            next if constant?(from) && !held.constant?((_ = from).name) && may.empty?

            # Only a send and a method object run the name on their receiver.
            on = by.equal?(sent(node, sends).last.first) && !PASSING.include?(node.name)
            shown = by.is_a?(Prism::BlockArgumentNode) || PUBLIC.include?(sent(node, sends).first)
            unwritten << [(node.receiver if on), on ? place : ANYWHERE, unwritten(node, by, sends), may, shown]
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
      unwritten.each do |receiver, place, passed, may, shown|
        written.union(may).each { (found[_1] ||= []).concat(passed) if !(shown && hidden?(names.fetch(_1))) && reaches?(receiver, names.fetch(_1), place, above[_1]) }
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

      queue = [Prism.parse(text).value] #: Array[Prism::Node]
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

      head, tail = [node.parts.first, node.parts.last].map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : "" }
      !"#{head}#{tail}".empty? && name.match?(/\A#{head}.*#{tail}\z/m)
    end
    private_class_method :partly?

    # The texts that may call by one of the names: first the ones that read
    # what may hold one, then the rest.
    # @rbs values: LibraryValues
    #: (LibraryValues) -> Array[Regexp]
    def self.about(values) = [values.read, spelling(values.names), PARTLY, ANSWERED]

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
    # it holds, so no text shows which name that is.
    # @rbs by: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.answered?(by)
      case by
      when Prism::CallNode
        from = by.receiver
        GETS.include?(by.name) || (!from.nil? && (LibraryValues::WIDE.any? { from.is_a?(_1) } || answered?(from)))
      when Prism::SplatNode then answered?(by.expression)
      when Prism::DefNode, Prism::LambdaNode, Prism::BlockArgumentNode, nil then false
      # A choice, a parenthesis, or a string made of it gives it on.
      else by.compact_child_nodes.any? { answered?(_1) }
      end
    end
    private_class_method :answered?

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
