# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "literal"
require_relative "closed_world"
require_relative "folds"

module Sigfactory
  # Pure: a library's Ruby text and the names of class methods of the app
  # in, the calls in it that may reach one of them out, each with what it
  # passes. GivenNames reads every caller of such a method from the app's
  # texts. A library that holds an object of the class reaches the class
  # through it, as `object.class.load(rows, :last)` does, and no text of the
  # app shows that. Reflect asks this of each Ruby file of the bundle,
  # loaded or not, since a library may load one of its files at any time.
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

    # What the names of a text may hold beside what stands there: the
    # constants that it writes, nil where it may write any; the locals that
    # hold the block of a def and nothing else; and the names of its defs,
    # where it asks for the one that runs with `__method__`.
    Held = Data.define(
      :constants, #: Set[Symbol]?
      :blocks, #: Set[Symbol]
      :itself #: Set[String]
    )

    class Held
      # The nodes that give a local a value of another kind.
      BINDS = [Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode, Prism::BlockLocalVariableNode,
               Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode].freeze #: Array[Class]

      # A const_set and a local_variable_set count wherever the text spells
      # one, since the name that they take may be computed.
      # @rbs tree: Prism::Node
      #: (Prism::Node) -> Held
      def self.of(tree)
        blocks, bound, defs, called = Array.new(4) { Set.new } #: [Set[Symbol?], Set[Symbol?], Set[String], Set[Symbol]]
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::BlockParameterNode then blocks << node.name

          when Prism::DefNode then defs << node.name.to_s
          when Prism::CallNode then called << node.name
          when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode then called.merge(LibraryCalls.spells(node, SETTERS))
          else bound << (_ = node).name if BINDS.any? { node.is_a?(_1) }
          end
        end
        new(constants: (Redefined.assigned_constants([tree]) unless called.include?(:const_set)), blocks: called.include?(:local_variable_set) ? Set.new : (blocks - bound).filter_map(&:itself).to_set,
            itself: called.include?(:__method__) ? defs : Set.new)
      end

      SETTERS = %i[const_set local_variable_set].freeze #: Array[Symbol]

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

    # A second name for a method: an alias, or a method made of the first.
    RENAMES = /\balias(?:_method)?[ (]+:?["']?(\w+[?!]?)["']?,?\s+:?["']?(\w+[?!]?)|\bdefine_method[ (]+:?["']?(\w+[?!]?)["']?\s*,([^\n]*)/n #: Regexp

    # The calls of a callable.
    CALLS = %i[call bind_call [] === yield curry].freeze #: Array[Symbol]

    # The calls that take a name and run nothing by it.
    INERT = %i[respond_to? alias_method].freeze #: Array[Symbol]

    # The calls that run or name a file.
    REQUIRES = %i[require require_relative load autoload].freeze #: Array[Symbol]

    # Where a call stands: the def that runs it, with no block between, and
    # whether self may be a class of the app there.
    Place = Data.define(
      :method, #: Prism::DefNode?
      :host, #: String?
      :open #: bool
    )

    # What the calls of a text pass, by the name they may call. names gives
    # for each name the last names of the classes that define it, since a
    # constant in a library is the library's own unless it is called like
    # one of them. selves are the last names of the classes and modules
    # whose methods a class answers for itself, as Object's and Class's: in
    # the methods of any other, self is no class of the app.
    # sends are the names of a send, with the ones that the libraries give
    # it (renames).
    # @rbs text: String
    # @rbs names: Hash[String, Array[String]]
    # @rbs selves: Set[String]
    # @rbs sends: Array[Symbol]
    #: (String, Hash[String, Array[String]], Set[String], ?Array[Symbol]) -> Hash[String, Array[passed]]
    def self.in(text, names, selves, sends = SENDS)
      found = {} #: Hash[String, Array[passed]]
      return found if names.empty? || !(text.b.match?(mentions(names.keys)) || text.b.match?(PARTLY) || text.b.match?(CODEPOINTS))

      result = Prism.parse(text)
      # A template of a generator, which no process runs as it is.
      return found unless result.success?

      # Where the text spells the name of a send as a value, the send may
      # run anywhere, so each name that the text writes may be what runs. A
      # callable of `method` is common, as `Kernel.instance_method(:method)`,
      # and takes the name where it is called; an eval takes it in a code.
      handed = Set.new #: Set[Symbol]
      held = Held.of(result.value)
      written = Set.new #: Set[String]
      calls = Set.new #: Set[String]
      codes = Set.new #: Set[[String, passed]]
      # The calls that run a method by a name that stands elsewhere, each
      # with what it passes. Any name that the text writes may be that one.
      unwritten = [] #: Array[[Prism::Node?, Place, Array[passed]]]

      # What the node around it settles: the name of a send that is handed
      # to one, a name that nothing runs by, and the block of a definer.
      settled = Set.new.compare_by_identity #: Set[Prism::Node]
      modules = Set.new.compare_by_identity #: Set[Prism::Node?]
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node

        when Prism::CallNode then modules << node.block if node.name == :class_methods && node.receiver.nil?
        when Prism::AliasMethodNode then settled << node.new_name << node.old_name
        # An alias of the def that stands beside it.
        when Prism::StatementsNode
          own = node.body.filter_map { |each| each.name.to_s if each.is_a?(Prism::DefNode) }
          settled.merge(node.body.select { |each| own.include?(aliased(each)) })
        end
      end
      queue = [[result.value, Place.new(method: nil, host: nil, open: true)]] #: Array[[Prism::Node, Place]]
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
          place = Place.new(method: nil, host: host, open: selves.include?(host))
        # The class of an object that only the run knows.
        when Prism::SingletonClassNode then place = Place.new(method: nil, host: nil, open: true) unless node.expression.is_a?(Prism::SelfNode)
        when Prism::DefNode then place = place.with(method: node, open: place.open || !(node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)))
        # A block may run with any object as self, but the body of a method
        # that a class or a module defines on itself has the self of a def.
        # A concern's class_methods opens a module.
        when Prism::BlockNode, Prism::LambdaNode
          place = settled.include?(node) ? place.with(method: nil) : Place.new(method: nil, host: (place.host if modules.include?(node)), open: true)
        when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
          written.merge(named(node, names)) unless settled.include?(node)
          handed.merge(spells(node, sends)) unless settled.include?(node)
          codes.merge(names.keys.select { mentions([_1]).match?(node.unescaped.b) }.map { [_1, node.unescaped.strip == _1 ? [] : nil] }) if node.is_a?(Prism::StringNode)

        when Prism::CallNode
          settled.merge(relayed(node, sends))
          settled.merge(node.arguments&.arguments || []) if INERT.include?(node.name)
          settled << node.block if node.block && %i[define_method define_singleton_method].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          (passed = unwritten(node, sends, held)) && unwritten << [node.receiver, place, passed]
          (node.arguments&.arguments || []).each { calls.merge(named(_1, names)) } if CALLS.include?(node.name)
          called(node, names, place, sends).each { |name, passed| (found[name] ||= []).concat(passed) }
        end
        node.compact_child_nodes.each { queue << [_1, place] }
      end
      open = Set.new #: Set[String]
      open.merge(written) if handed.any? { sends.include?(_1) }
      open.merge(calls) unless handed.empty?
      open.merge(names.keys.select { held.itself.include?(_1) })
      open.each { (found[_1] ||= []) << nil }
      unwritten.each do |receiver, place, passed|
        written.each { (found[_1] ||= []).concat(passed) if reaches?(receiver, names.fetch(_1), place) }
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

    # The files that a text runs by a path it writes, each with the call.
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
        found << [node.name, path.unescaped] if path.is_a?(Prism::StringNode)
      end
      found
    end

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

    # @rbs names: Array[String]
    #: (Array[String]) -> Regexp
    def self.mentions(names) = Regexp.new("(?<![a-zA-Z0-9_])(?:#{names.map { spelled(_1) }.join("|")})(?![a-zA-Z0-9_])".b, Regexp::NOENCODING)
    private_class_method :mentions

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
    #: (Prism::CallNode, Hash[String, Array[String]], Place, Array[Symbol]) -> Hash[String, Array[passed]]
    def self.called(node, names, place, sends)
      call, arguments = sent(node, sends)
      found = {} #: Hash[String, Array[passed]]
      # Each element of what the call yields, with the rest as arguments.
      block = node.block
      named(block.expression, names).each { found[_1] = [nil] } if block.is_a?(Prism::BlockArgumentNode)
      reached = ->(name) { reaches?(node.receiver, names.fetch(name), place) } #: ^(String) -> bool
      if ClosedWorld::STRING_EVALS.include?(call)
        code = arguments.map(&:slice).join("\n").b
        names.each_key { found[_1] = [nil] if code.match?(mentions([_1])) }
      elsif ClosedWorld::METHOD_OBJECTS.include?(call) then named(arguments.first, names).each { found[_1] = [nil] if reached.(_1) }
      elsif sends.include?(call)
        named(arguments.first, names).each { found[_1] = passed(arguments.drop(1), nil) if reached.(_1) }
        # What the first one gives may be a send, which takes the name next.
        arguments.drop(1).flat_map { named(_1, names) }.each { found[_1] = [nil] if reached.(_1) } if computed?(arguments.first)

      elsif PASSING.include?(call) then arguments.flat_map { named(_1, names) }.each { found[_1] = [nil] }
      elsif call == :to_proc then named(node.receiver, names).each { found[_1] = [nil] }
      elsif names.key?(name = call.to_s) && reached.(name)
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

    # What a call passes to a method whose name it does not write, nil where
    # it writes the name or runs none.
    # @rbs node: Prism::CallNode
    # @rbs sends: Array[Symbol]
    # @rbs held: Held
    #: (Prism::CallNode, Array[Symbol], Held) -> Array[passed]?
    def self.unwritten(node, sends, held)
      block = node.block
      other = lambda do |given|
        given = given.expression if given.is_a?(Prism::SplatNode)
        case given
        when Prism::ConstantReadNode, Prism::ConstantPathNode then held.constant?(given.name)
        when Prism::CallNode then given.name != :__method__
        else !given.nil? && !given.is_a?(Prism::KeywordHashNode) && computed?(given)
        end
      end #: ^(Prism::Node?) -> bool
      return [nil] if block.is_a?(Prism::BlockArgumentNode) && (each = block.expression) && !callable?(each, held) && other.(each)

      call, arguments = sent(node, sends)
      if sends.include?(call) then passed(arguments.drop(1), nil) if other.(arguments.first)
      elsif ClosedWorld::METHOD_OBJECTS.include?(call) then [nil] if other.(arguments.first)
      elsif PASSING.include?(call) then [nil] if !block.is_a?(Prism::BlockNode) && arguments.any? { other.(_1) }
      elsif call == :to_proc then [nil] if other.(node.receiver)
      end
    end
    private_class_method :unwritten

    # Whether a block argument is a callable: one that its text makes, or
    # the block that a def takes.
    # @rbs node: Prism::Node
    # @rbs held: Held
    #: (Prism::Node, Held) -> bool
    def self.callable?(node, held)
      case node
      when Prism::LambdaNode, Prism::NilNode then true
      when Prism::LocalVariableReadNode then held.blocks.include?(node.name)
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
      return [] unless node.slice.gsub(/\#\{.*\}/m, "").match?(/[a-z]{2}/)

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
    # @rbs names: Hash[String, Array[String]]
    #: (Prism::Node?, Hash[String, Array[String]]) -> Array[String]
    def self.named(node, names)
      name = literal(node)
      name ? names.keys & [name] : names.keys.select { partly?(node, _1) }
    end
    private_class_method :named

    # The arguments with each list that a splat writes out in its place.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Prism::Node]
    def self.unpacked(arguments)
      arguments.flat_map { |each| each.is_a?(Prism::SplatNode) && (list = each.expression).is_a?(Prism::ArrayNode) ? unpacked(list.elements) : [each] }
    end
    private_class_method :unpacked

    # Whether a receiver may be a class of the app.
    # @rbs receiver: Prism::Node?
    # @rbs owners: Array[String]
    # @rbs place: Place
    #: (Prism::Node?, Array[String], Place) -> bool
    def self.reaches?(receiver, owners, place)
      case receiver
      when nil, Prism::SelfNode then place.open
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
