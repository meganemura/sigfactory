# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "../assigned"
require_relative "../checker/implements"
require_relative "../parameters"
require_relative "reassigned"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Keeps the class of a collection whose elements are in doubt. A def that
  # reads one CollectionFlow calls changed lost every type before, though an
  # Array stays an Array whatever it holds. This says what the checker must
  # be told so that it carries the doubt itself: each local of such a def
  # that holds a collection gets a note that says `::Array[untyped]`,
  # and what leaves the def has its elements untyped too. No list of calls
  # says where an element goes: the checker does.
  #
  # A def stands only where the notes reach every collection that may be the
  # changed one. A block's parameter, a multiple write, and the result of a
  # call take no note, so what the checker says of their type decides, and
  # where it does not say, the def is held whole.
  #
  # It is pure: defs, texts, and what the checker said in, notes and the
  # defs that stand out. It knows Prism and RBS, and nothing of files,
  # Rails, or how a note reaches the checker.
  class Widened
    # @rbs @types: Hash[String, String?]
    # @rbs @notes: Hash[[String, Integer], Hash[String, String]]
    # @rbs @turns: Hash[[String, Integer], Integer]
    # @rbs @stands: Set[[String, Integer]]
    # @rbs @freed: Set[[[String, Integer], String]]
    # @rbs @lines: Hash[String, Hash[Integer, [String, String]]]
    # @rbs @constants: Set[Symbol]
    # @rbs @kept: Set[Symbol]
    # @rbs @apart: ^(String) -> bool

    # A def that reads a changed collection: unsafe has the names, as
    # CollectionFlow spells them, that may be one, and open says that no note
    # can help, since code reaches its locals without naming them.
    Held = Data.define(
      :entry, #: Assigned::Def
      :unsafe, #: Set[String]
      :open #: bool
    )

    # The classes whose methods hand a block nothing but their elements, so
    # one with untyped elements hands it untyped values.
    CORE = /\A(?:untyped|\(?::(?::(?:Array|Hash|Set|Enumerator|Enumerator::Lazy)\[untyped(?:, untyped)*\])(?: \| nil\))?)\z/ #: Regexp

    # The classes that have no elements, or write each one in their type.
    PLAIN = %w[
      ::Array ::Hash ::Set ::Enumerator ::Enumerator::Lazy ::Range ::String ::Symbol ::Integer ::Float ::Rational ::Complex
      ::BigDecimal ::NilClass ::TrueClass ::FalseClass ::Time ::Date ::DateTime ::Regexp ::Proc ::Method
    ].freeze #: Array[String]

    # Ruby's and Rails' own classes of one value, which hold no element.
    LONE = %w[
      ::String ::Symbol ::Integer ::Float ::Rational ::Complex ::BigDecimal ::NilClass ::TrueClass ::FalseClass ::Time ::Date ::DateTime
      ::Regexp ::ActiveSupport::TimeWithZone ::ActiveSupport::SafeBuffer
    ].freeze #: Array[String]

    # The types that say nothing of a value's class.
    OPEN = /\b(?<!:)(?:untyped|void|top|self|instance|class)\b(?!:)/ #: Regexp

    # The queries of a model. Those of a record's association are left out:
    # the array in one can change.
    QUERIES = /\A::[\w:]+::ActiveRecord_(?:Relation|AssociationRelation)\z/ #: Regexp

    # The methods that Ruby calls on an object that code takes apart, with no
    # call of the name in the text. A for calls each, so reread? asks for one.
    TAKING = %w[to_a to_ary to_hash to_proc deconstruct deconstruct_keys].freeze #: Array[String]

    # How often the notes of a def may change. A type that a note gives may
    # make another note, and one that never settles would hold up the rounds
    # of every other def, so its def is held whole from then on.
    TURNS = 4 #: Integer

    # The calls that hand their block the receiver itself.
    ITSELF = %i[tap then yield_self].freeze #: Array[Symbol]

    # A relation holds records of its model alone, and a range does not change.
    FIXED = /(?:\A|::)(?:Relation|Range)\z/ #: Regexp

    # A name of a type that starts with a small letter: an alias.
    ALIAS = /(?:::|\A|[(|&\[,?\s])(?!(?:nil|bool|untyped|void|top|bot|self|instance|class|singleton|true|false)\b)[a-z_]\w*(?!\w*:|::)/ #: Regexp

    # Ruby's own classes, whose methods make each collection they give anew,
    # but for the ones that give back the receiver or an element of it.
    OWN = /\A::(?:Array|Hash|Set|String|Symbol|Integer|Float|Range|Enumerable|Enumerator(?:::Lazy)?|MatchData|Regexp|Random|Time|Date|Math|SecureRandom)[#.]/ #: Regexp

    # What a call of Kernel's raise reached: it gives no value.
    ENDS = [["::Kernel#raise"], ["::Kernel#fail"], ["::Object#raise"], ["::Object#fail"]].freeze #: Array[Array[String]]

    # The calls of Ruby's collections and of a relation that only test what
    # their block gives.
    TESTS = %i[select filter reject any? all? none? one? count find detect find_index partition take_while drop_while].freeze #: Array[Symbol]

    # Whose method such a call reached. The classes of a model's queries bear
    # its name, and declare what Active Record's own answer.
    TESTED = /\A::(?:Array|Hash|Set|Range|Enumerable|Enumerator(?:::Lazy)?|ActiveRecord::[\w:]+|[\w:]+::ActiveRecord_(?:Relation|AssociationRelation|Associations_CollectionProxy))#/ #: Regexp

    # @rbs constants: Set[Symbol] -- the constants whose name, on any owner, is a class or a module
    # @rbs kept: Set[Symbol] -- the constants whose list or table the texts leave as it is written (ConstantElements)
    # @rbs apart: ^(String) -> bool -- whether an object of the class is no collection and gives none unasked
    #: (?constants: Set[Symbol], ?kept: Set[Symbol], ?apart: ^(String) -> bool) -> void
    def initialize(constants: Set.new, kept: Set.new, apart: ->(_) { false })
      @constants = constants
      @kept = kept
      @apart = apart
      @types = {}
      @notes = {}
      @turns = {}
      @stands = Set.new
      @freed = Set.new
      @lines = {}
    end

    # The notes the checker is to read the next time: by path and line, the
    # local's name and type.
    attr_reader :lines #: Hash[String, Hash[Integer, [String, String]]]

    # Whether the def on a line of a path stands: the checker read it with
    # its notes, and each type that leaves it goes through type.
    #: ([String, Integer]) -> bool
    def stands?(place) = @stands.include?(place)

    # The type with nothing said of what a collection holds: the type
    # arguments of a class are untyped, and a tuple and a record are the
    # Array and the Hash they are. nil for a text that is no type of RBS.
    #: (String) -> String?
    def type(text)
      return @types.fetch(text) if @types.key?(text)

      @types[text] = widen(text)
    end

    # Whether a type says nothing of what a collection holds.
    #: (String?) -> bool
    def wide?(text) = text.nil? || text == "untyped" || type(text) == text

    # Whether a value of a type gives no typed element, also where it is
    # handed on: a type that names a class of the project says nothing of a
    # collection above that class.
    #: (String?) -> bool
    def bare?(text)
      return false unless text && wide?(text)

      text.gsub(/singleton\([\w:]+\)/, "").scan(/::[A-Z][\w:]*/).all? { PLAIN.include?(_1) }
    end

    # Decides, from what the checker said with the notes of the last call in
    # place, which defs stand and which notes the next check reads. The
    # answer is whether those notes changed, so that the caller checks again.
    # A def whose notes are new does not stand until then.
    # @rbs held: Hash[[String, Integer], Held]
    # @rbs texts: Hash[String, String] -- what the checker reads, without these notes
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs calls: Array[Parameters::Call]
    # @rbs given: Hash[[String, String], Array[String]] -- the types of a parameter, by its method and its name
    # @rbs changing: ^(Parameters::Call) -> bool -- whether a call may put another element in its receiver, or in what it is given
    #: (Hash[[String, Integer], Held], Hash[String, String], Array[Reassigned::LocalWrite], Array[Parameters::Call], Hash[[String, String], Array[String]], ^(Parameters::Call) -> bool) -> bool
    def read(held, texts, writes, calls, given, changing)
      rows = writes.group_by { [_1.path, _1.line, _1.column] } #: Hash[[String, Integer, Integer], Array[Reassigned::LocalWrite]]
      called = calls.group_by(&:path) #: Hash[String, Array[Parameters::Call]]
      free = {} #: Hash[String, Free]
      before = @notes
      notes = {} #: Hash[[String, Integer], Hash[String, String]]
      lines = {} #: Hash[String, Hash[Integer, [String, String]]]
      stands = Set.new #: Set[[String, Integer]]
      held.each do |place, row|
        path = place.first
        text = texts[path] or next
        next if row.open || @turns.fetch(place, 0) > TURNS

        nodes = nodes_of(row.entry.node)
        wanted = wanted(row, nodes, rows, given) or next
        unless wanted.empty?
          places = (free[path] ||= Free.new(text)).lines(row.entry.node)
          next if places.nil? || places.size < wanted.size

          at = lines[path] ||= {} #: Hash[Integer, [String, String]]
          wanted.each_with_index { |(name, type), i| at[places.fetch(i)] = [name, type] }
        end
        notes[place] = wanted
        unless before.fetch(place, nil).to_h == wanted
          @turns[place] = @turns.fetch(place, 0) + 1
          next
        end

        within = (called[path] || []).select { (place.last..row.entry.node.location.end_line).cover?(_1.line) }
        spot = writes.select { _1.path == path }.group_by { [_1.line, _1.column] } #: Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]
        stands << place if within.none? { |call| (!wide?(call.receiver_type) && changing.call(call)) || below?(call) } && seen?(row, nodes, within, wanted, spot)
      end
      changed = lines != @lines
      @notes = notes
      @lines = lines
      @stands = stands
      changed
    end

    # Takes the notes of untyped away from the locals that `||=` or `&&=`
    # writes, once for each: such a note leaves the write untyped as well,
    # whatever it gives, so nothing else would end one that came before the
    # rounds had typed that value. One that is asked for again stays. Says
    # whether any went.
    # @rbs held: Hash[[String, Integer], Held]
    #: (Hash[[String, Integer], Held]) -> bool
    def free(held)
      going = @notes.slice(*held.keys).flat_map do |place, notes|
        kept = nodes_of(held.fetch(place).entry.node).filter_map { _1.name.to_s if _1.is_a?(Prism::LocalVariableOrWriteNode) || _1.is_a?(Prism::LocalVariableAndWriteNode) }
        kept.uniq.select { notes[_1] == "untyped" }.map { [place, _1] }
      end.to_set - @freed #: Set[[[String, Integer], String]]
      return false if going.empty?

      @freed.merge(going)
      @notes = @notes.to_h { |place, notes| [place, notes.reject { |name, _| going.include?([place, name]) }] }
      @lines = @lines.to_h do |path, notes|
        names = going.filter_map { |(at, line), name| [line..held.fetch([at, line]).entry.node.location.end_line, name] if at == path } #: Array[[Range[Integer], String]]
        [path, notes.reject { |line, (name, _)| names.any? { |lines, gone| gone == name && lines.cover?(line) } }]
      end
      true
    end

    # The notes without the ones on a line that another note of the same round
    # takes (LocalNotes): the checker reads one annotation to a line, and two
    # leave the whole file unread. read finds the other note in the text then,
    # and lets no def with one stand.
    # @rbs lines: Hash[String, Hash[Integer, [String, String]]]
    # @rbs others: Hash[String, Hash[Integer, [String, String]]]
    #: (Hash[String, Hash[Integer, [String, String]]], Hash[String, Hash[Integer, [String, String]]]) -> Hash[String, Hash[Integer, [String, String]]]
    def self.beside(lines, others)
      lines.to_h { |path, notes| [path, notes.reject { |line, _| others.dig(path, line) }] }
    end

    # Where a note of a local can go in a def: at the end of a statement of
    # its own body, or of the line that opens it, with no comment there.
    class Free
      # @rbs @text: Array[String]
      # @rbs @commented: Set[Integer]
      # @rbs @annotated: Array[Integer]
      # @rbs @defs: Hash[[Symbol, Integer], Prism::DefNode]

      #: (String) -> void
      def initialize(text)
        result = Trees.parse(text)
        @text = text.lines
        @commented = result.comments.flat_map { (_1.location.start_line.._1.location.end_line).to_a }.to_set
        @annotated = result.comments.filter_map { _1.location.start_line if _1.slice.match?(/@type\s+(?:var|ivar)\b|\A#:/) }
        @defs = {}
        nodes = [result.value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          @defs[[node.name, node.location.start_line]] = node if node.is_a?(Prism::DefNode)
        end
      end

      # The free lines of a def, nil where the author gives a value a type
      # there, which a note would speak against.
      #: (Prism::DefNode) -> Array[Integer]?
      def lines(node)
        node = @defs[[node.name, node.location.start_line]] or return
        range = node.location.start_line..node.location.end_line
        return if @annotated.any? { range.cover?(_1) } || !node.end_keyword_loc

        body = node.body
        statements = Implements.statements(body)
        found = [Implements.note_line(node), *statements.map { ends(_1) }].compact.uniq
        found.reject { @commented.include?(_1) }
      end

      private

      #: (Prism::Node) -> Integer?
      def ends(node)
        line = @text[node.location.end_line - 1] or return
        node.location.end_line if line.byteslice(node.location.end_column..).to_s.strip.empty?
      end
    end

    private

    #: (Prism::DefNode) -> Array[Prism::Node]
    def nodes_of(fn)
      nodes = [fn] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end

    # The note of each local that needs one, nil where a local that needs one
    # can take none.
    # @rbs held: Held
    # @rbs nodes: Array[Prism::Node]
    # @rbs rows: Hash[[String, Integer, Integer], Array[Reassigned::LocalWrite]]
    # @rbs given: Hash[[String, String], Array[String]]
    #: (Held, Array[Prism::Node], Hash[[String, Integer, Integer], Array[Reassigned::LocalWrite]], Hash[[String, String], Array[String]]) -> Hash[String, String]?
    def wanted(held, nodes, rows, given)
      fn = held.entry.node
      return if nodes.count { _1.is_a?(Prism::DefNode) } > 1

      types = Hash.new { |hash, name| hash[name] = [] } #: Hash[Symbol, Array[String?]]
      own = parameters(fn)
      own.each do |name, kind|
        types[name] = case kind
                      when :list then ["::Array[untyped]"]
                      when :pairs then ["::Hash[untyped, untyped]"]
                      else given.fetch([fn.name.to_s, name.to_s], ["untyped"])
                      end
      end
      unnoted = targets(nodes)
      nodes.each do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          found = rows.fetch([held.entry.path, node.location.start_line, node.location.start_character_column], nil)
          types[node.name].concat(found ? found.map(&:type) : [node.is_a?(Prism::LocalVariableWriteNode) || !held.unsafe.include?("#{fn.name}:#{node.name}") ? "untyped" : nil])
        when Prism::LocalVariableOperatorWriteNode
          # The checker's rows hold no type for these, so the name says
          # nothing where it may be a changed one.
          types[node.name] << (held.unsafe.include?("#{fn.name}:#{node.name}") ? nil : "untyped")
        end
      end
      notes = {} #: Hash[String, String]
      types.sort_by { _1.first.to_s }.each do |name, found|
        unsafe = held.unsafe.include?("#{fn.name}:#{name}")
        kinds = own.fetch(name, nil)
        next if found.all? { _1 && wide?(_1) } && !(unsafe && %i[list pairs].include?(kinds)) && !(unsafe && kinds == :one && !given.key?([fn.name.to_s, name.to_s]))
        # A note on a name that a block or a pattern binds too would not
        # reach that one.
        return if unnoted.include?(name)

        wide = found.map { _1 && type(_1) }
        if wide.any? { _1.nil? || _1 == "untyped" }
          notes[name.to_s] = "untyped"
          next
        end
        # The checker takes a noted name as the type from the start of the
        # def, and Ruby gives nil until a write ran.
        wide << "nil" unless own.key?(name) || first_written?(fn, nodes, name)
        notes[name.to_s] = Results.union(wide.compact)
      end
      notes
    end

    # Whether a local is written by a statement of the def's own body before
    # anything else names it.
    #: (Prism::DefNode, Array[Prism::Node], Symbol) -> bool
    def first_written?(fn, nodes, name)
      body = fn.body
      return false unless body.is_a?(Prism::StatementsNode)

      write = body.body.find { _1.is_a?(Prism::LocalVariableWriteNode) && _1.name == name } or return false
      nodes.none? { named(_1) == name && !_1.equal?(write) && _1.location.start_offset < write.location.end_offset }
    end

    # The name a node gives or reads, of anything but a call.
    #: (Prism::Node) -> Symbol?
    def named(node)
      given = node #: untyped
      name = given.name if given.respond_to?(:name) && !given.is_a?(Prism::CallNode)
      name if name.is_a?(Symbol)
    end

    # Whether a call reached a method of a collection on a value whose type
    # names no element, as one of a class below `Array[Integer]` does.
    #: (Parameters::Call) -> bool
    def below?(call)
      type = call.receiver_type or return false
      !type.include?("[") && type != "untyped" && !type.match?(/\A[(]?[\[{]/) && type.match?(/\A\(?::[A-Z:]/) && call.reached.any? { _1.match?(/\A::(?:Array|Hash|Set)#/) }
    end

    # The parameters of a def and how each is given: one value, the list of
    # a splat, or the pairs of a keyword splat.
    #: (Prism::DefNode) -> Hash[Symbol, Symbol]
    def parameters(fn)
      params = fn.parameters or return {}
      found = {} #: Hash[Symbol, Symbol]
      [*params.requireds, *params.optionals, *params.posts, *params.keywords].each { |one| (name = named(one)) && found[name] = :one }
      rest = params.rest
      (name = rest.name) && found[name] = :list if rest.is_a?(Prism::RestParameterNode)
      pairs = params.keyword_rest
      (name = pairs.name) && found[name] = :pairs if pairs.is_a?(Prism::KeywordRestParameterNode)
      found
    end

    # The names that a block, a pattern, a rescue, a for, or a multiple write
    # binds, which no note on the def reaches.
    #: (Array[Prism::Node]) -> Set[Symbol]
    def targets(nodes)
      found = Set.new #: Set[Symbol]
      nodes.each do |node|
        case node
        when Prism::LocalVariableTargetNode then found << node.name
        when Prism::BlockNode, Prism::LambdaNode
          inner = [node.parameters].compact #: Array[Prism::Node]
          inner.each do |part|
            inner.concat(part.compact_child_nodes)
            name = named(part)
            found << name if name && part.class.name.to_s.match?(/ParameterNode\z|BlockLocalVariableNode\z/)
          end
          found.merge(%i[_1 _2 _3 _4 _5 _6 _7 _8 _9 it]) if node.parameters.is_a?(Prism::NumberedParametersNode) || node.parameters.is_a?(Prism::ItParametersNode)
        when Prism::MultiTargetNode
          # A parameter taken apart, `def add((a, b))`, binds its parts.
          node.compact_child_nodes.each { found << _1.name if _1.is_a?(Prism::RequiredParameterNode) }
        end
      end
      found
    end

    # Whether the checker says of every value that takes no note and may be a
    # changed collection that its elements are untyped: a name that targets
    # gives, and a call on self.
    # @rbs held: Held
    # @rbs nodes: Array[Prism::Node]
    # @rbs calls: Array[Parameters::Call]
    # @rbs notes: Hash[String, String]
    # @rbs writes: Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]
    #: (Held, Array[Prism::Node], Array[Parameters::Call], Hash[String, String], Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]) -> bool
    def seen?(held, nodes, calls, notes, writes)
      fn = held.entry.node
      above = {} #: Hash[Prism::Node, Prism::Node]
      above = above.compare_by_identity
      nodes.each { |node| node.compact_child_nodes.each { above[_1] = node } }
      rows = calls.group_by { [_1.line, _1.name] } #: Hash[[Integer, String], Array[Parameters::Call]]
      unnoted = targets(nodes).select { held.unsafe.include?("#{fn.name}:#{_1}") }.to_set
      return false if reread?(held, nodes, above, rows, writes)

      fed = fed(nodes, above, rows)
      # The value of a write has the type of its right side, whatever the
      # note says of the name.
      return false unless nodes.all? do |node|
        case node
        when Prism::LocalVariableWriteNode
          !notes.key?(node.name.to_s) || used_wide?(node, above, rows)
        when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          !notes.key?(node.name.to_s) || used_wide?(node, above, rows)
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode
          !held.unsafe.include?(node.name.to_s) || used_wide?(node, above, rows)
        else true
        end
      end
      nodes.all? do |node|
        case node
        when Prism::LocalVariableReadNode
          !unnoted.include?(node.name) || fed.include?(node.name) || used_wide?(node, above, rows)
        when Prism::ItLocalVariableReadNode
          !unnoted.include?(:it) || fed.include?(:it) || used_wide?(node, above, rows)
        when Prism::CallNode
          own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          !own || ends?(rows.fetch([node.location.start_line, node.name.to_s], [])) || !held.unsafe.include?(node.name.to_s) || used_wide?(node, above, rows)
        when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode,
             Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode
          # No row says what such a write stores in.
          on = node.receiver
          on.nil? || on.is_a?(Prism::SelfNode) || on.is_a?(Prism::InstanceVariableReadNode) ||
            (on.is_a?(Prism::LocalVariableReadNode) && (!unnoted.include?(on.name) || fed.include?(on.name)))
        else true
        end
      end
    end

    # Whether the def may read a changed collection again by a way that no
    # note reaches: from where it came. `a = [o.items].first; a << "x"` leaves
    # the checker its type of `o.items`. How the list got from there to the
    # changed name has too many forms to follow, so this asks the def and not
    # the value: with two reads from outside it that may give a collection, one
    # of them taking its elements' type, each may be the changed one. A value
    # with no type counts, since a note may be what took its type away
    # (`w = [o]; w.first.items << "x"`).
    # @rbs held: Held
    # @rbs nodes: Array[Prism::Node]
    # @rbs above: Hash[Prism::Node, Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    # @rbs writes: Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]
    #: (Held, Array[Prism::Node], Hash[Prism::Node, Prism::Node], Hash[[Integer, String], Array[Parameters::Call]], Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]) -> bool
    def reread?(held, nodes, above, rows, writes)
      fn = held.entry.node
      # An overload that an untyped argument chose may give another class, and
      # what is called on its value goes by the wrong one.
      told = nodes.none?(Prism::ForNode) && rows.each_value.none? { |found| found.any? { _1.kind == "typed" && _1.gives.nil? } }
      sources = parameters(fn).count { |name, _| held.unsafe.include?("#{fn.name}:#{name}") }
      typed = 0
      nodes.each do |node|
        if node.is_a?(Prism::BlockArgumentNode)
          call = above.fetch(node, nil)
          use = call.is_a?(Prism::CallNode) ? passed(rows.fetch([call.location.start_line, call.name.to_s], [])) : :typed
        elsif held.unsafe.include?(own_name(node).to_s)
          # seen? asks what the checker says of it here.
          use = :named
        elsif outside?(node, above, rows)
          use = (given(node, rows) if told) || use(node, above, rows, writes)
          use = :named if use == :typed && node.is_a?(Prism::CallNode) && unknown?(rows.fetch([node.location.start_line, node.name.to_s], []))
        else next
        end
        sources += 1 unless use == :none
        typed += 1 if use == :typed
      end
      sources > 1 && typed.positive?
    end

    # What the value of a call or of a constant may be, by itself and whatever
    # becomes of it: none where its class is no collection, since a list that
    # it holds comes out by a call of its own, and named where the checker has
    # no type for it. nil where its type says that it may be a collection.
    # @rbs node: Prism::Node
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::Node, Hash[[Integer, String], Array[Parameters::Call]]) -> (:none | :named)?
    def given(node, rows)
      case node
      when Prism::ConstantReadNode then :none if @constants.include?(node.name)
      when Prism::ConstantPathNode then :none if node.name && @constants.include?(node.name)
      when Prism::CallNode
        types = rows.fetch([node.location.start_line, node.name.to_s], []).map(&:gives)
        return if types.empty?
        return :none if types.all? { _1 && single?(_1) }

        :named if types.all? { _1 && (%w[untyped void].include?(_1) || single?(_1)) }
      end
    end

    # Whether each class that a type names is no collection. A relation makes
    # each list it gives from an array that it freezes.
    #: (String) -> bool
    def single?(type)
      return false if type.match?(/[\[{^]/) || type.match?(ALIAS) || type.match?(OPEN)

      # A class's own object answers what the class extends.
      names = type.scan(/::[A-Z][\w:]*/) #: Array[String]
      names.all? { LONE.include?(_1) || _1.match?(QUERIES) || @apart.call(_1) }
    end

    # The name of an instance variable that a node reads, or of a method that
    # it calls on self.
    #: (Prism::Node) -> Symbol?
    def own_name(node)
      case node
      when Prism::InstanceVariableReadNode then node.name
      when Prism::CallNode then node.name if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      end
    end

    # Whether a node gives a value that something outside the def may hold:
    # a constant, a global, what a block or a method above gives, or a call
    # that is not one of Ruby's own. What Ruby's own give comes from their
    # receiver and arguments, which are nodes of their own here. A constant
    # whose list no code changes or hands on is no changed collection.
    # @rbs node: Prism::Node
    # @rbs above: Hash[Prism::Node, Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node], Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def outside?(node, above, rows)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        !above[node].is_a?(Prism::ConstantPathNode) && !(node.name && @kept.include?(node.name))
      when Prism::GlobalVariableReadNode, Prism::ClassVariableReadNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode
        true
      when Prism::CallNode
        on = node.receiver
        return false if node.name == :new && (on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode))

        found = rows.fetch([node.location.start_line, node.name.to_s], [])
        found.empty? || !found.all? { |row| row.receiver_type.to_s.match?(/\A[\[{]/) || collection?(row.receiver_type) || ENDS.include?(row.reached) || (!row.reached.empty? && row.reached.all? { _1.match?(OWN) }) }
      else false
      end
    end

    # Whether a call only tests what its block gives.
    #: (Prism::Node?, Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def tested?(call, rows)
      return false unless call.is_a?(Prism::CallNode) && TESTS.include?(call.name)

      found = rows.fetch([call.location.start_line, call.name.to_s], [])
      !found.empty? && found.all? { |row| !row.reached.empty? && row.reached.all? { _1.match?(TESTED) } }
    end

    # What a place takes of a value whose type there the checker gave: named
    # where the type says that elements may be there and not which.
    #: (Array[String?]) -> (:none | :named | :typed)
    def taken(types)
      return :typed unless !types.empty? && types.all? { bare?(_1) }

      types.any? { _1.to_s.include?("untyped") } ? :named : :none
    end

    # Whether a type is a collection of Ruby's own whose elements have no
    # type, so that a method of its class says which body runs.
    #: (String?) -> bool
    def collection?(type) = !type.nil? && type != "untyped" && type.match?(CORE)

    # Whether each call the checker found had a receiver with no type, and
    # so gave a value with none.
    #: (Array[Parameters::Call]) -> bool
    def unknown?(found) = !found.empty? && found.all? { _1.receiver_type == "untyped" }

    # What a method that a call runs by its name gives (`map(&:items)`),
    # which no node of the call's own shows: nothing where the elements are
    # of Ruby's own classes, whose methods give what those classes hold.
    #: (Array[Parameters::Call]) -> (:none | :named | :typed)
    def passed(found)
      return :named if unknown?(found) || (!found.empty? && found.all? { _1.receiver_type && collection?(_1.receiver_type) })

      !found.empty? && found.all? { |row| (type = row.receiver_type) && !type.include?("untyped") && type.scan(/::[A-Z][\w:]*/).all? { PLAIN.include?(_1) } } ? :none : :typed
    end

    # What becomes of a value that another one holds or may be, by the use of
    # that one: its type there has the type of the value in it.
    # @rbs outer: Prism::Node
    # @rbs above: Hash[Prism::Node, Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    # @rbs writes: Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node], Hash[[Integer, String], Array[Parameters::Call]], Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]) -> (:none | :named | :typed)
    def within(outer, above, rows, writes)
      use(outer, above, rows, writes) == :typed ? :typed : :named
    end

    # What becomes of a value: none where it holds no collection whose
    # elements have a type, or nothing takes it; named where it only goes to
    # a name or out of the def, which a note or type widens; and typed where
    # the checker may take its elements' type.
    # @rbs node: Prism::Node
    # @rbs above: Hash[Prism::Node, Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    # @rbs writes: Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node], Hash[[Integer, String], Array[Parameters::Call]], Hash[[Integer, Integer], Array[Reassigned::LocalWrite]]) -> (:none | :named | :typed)
    def use(node, above, rows, writes)
      outer = above.fetch(node, nil)
      loop do
        around = above.fetch(outer, nil)
        break unless outer.is_a?(Prism::ParenthesesNode) || (outer.is_a?(Prism::StatementsNode) && around.is_a?(Prism::ParenthesesNode) && outer.body.last.equal?(node))

        node = outer
        outer = around
      end
      case outer
      when Prism::CallNode
        return :typed unless outer.receiver.equal?(node)

        found = rows.fetch([outer.location.start_line, outer.name.to_s], [])
        return :typed if found.empty? || found.any? { !wide?(_1.receiver_type) || below?(_1) }

        found.any? { _1.receiver_type.nil? || _1.receiver_type.include?("untyped") } ? :named : :none
      when Prism::ArgumentsNode
        call = above.fetch(outer, nil)
        return :typed unless call.is_a?(Prism::CallNode)

        found = rows.fetch([call.location.start_line, call.name.to_s], [])
        place = outer.arguments.index { _1.equal?(node) } || 0
        taken(found.map { |row| row.arguments.fetch(place, nil)&.last if row.spread.nil? })
      when Prism::AssocNode
        pairs = above.fetch(outer, nil)
        call = pairs.is_a?(Prism::KeywordHashNode) && (around = above.fetch(pairs, nil)) && above.fetch(around, nil)
        key = outer.key
        return within(outer, above, rows, writes) if pairs.is_a?(Prism::HashNode)
        return :typed unless call.is_a?(Prism::CallNode) && key.is_a?(Prism::SymbolNode) && outer.value.equal?(node)

        found = rows.fetch([call.location.start_line, call.name.to_s], [])
        taken(found.map { |row| row.keywords.fetch(key.unescaped, nil) if row.spread.nil? })
      when Prism::ArrayNode, Prism::HashNode, Prism::OrNode, Prism::AndNode then within(outer, above, rows, writes)
      when Prism::LocalVariableWriteNode
        found = writes.fetch([outer.location.start_line, outer.location.start_character_column], [])
        taken = taken(found.map(&:type))
        return taken unless taken == :typed && !found.empty? && found.none? { wide?(_1.type) }

        above.fetch(outer, nil).is_a?(Prism::StatementsNode) ? :named : :typed
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode then above.fetch(outer, nil).is_a?(Prism::StatementsNode) ? :named : :typed
      when Prism::StatementsNode
        return :none unless outer.body.last.equal?(node)

        case around = above.fetch(outer, nil)
        when Prism::DefNode then :named
        when Prism::BlockNode then tested?(above.fetch(around, nil), rows) ? :none : :typed
        else :typed
        end
      when Prism::DefNode then :named
      when Prism::EmbeddedStatementsNode, Prism::WhenNode, Prism::WhileNode, Prism::UntilNode then :none
      when Prism::RescueNode then :none
      when Prism::IfNode, Prism::UnlessNode then outer.predicate.equal?(node) ? :none : :typed
      else :typed
      end
    end

    # The names of blocks' parameters that are bound only by blocks of calls
    # on a collection whose elements the checker takes as untyped, so theirs
    # are too.
    # @rbs nodes: Array[Prism::Node]
    # @rbs above: Hash[Prism::Node, Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Array[Prism::Node], Hash[Prism::Node, Prism::Node], Hash[[Integer, String], Array[Parameters::Call]]) -> Set[Symbol]
    def fed(nodes, above, rows)
      good = Set.new #: Set[Symbol]
      bad = nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableTargetNode) }.to_set #: Set[Symbol]
      nodes.each do |node|
        next unless node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

        call = above[node]
        names = targets([node])
        wide = node.is_a?(Prism::BlockNode) && call.is_a?(Prism::CallNode) && call.receiver && plain?(call.arguments) && hands_wide?(call, rows)
        (wide ? good : bad).merge(names)
      end
      good - bad
    end

    #: (Prism::CallNode, Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def hands_wide?(call, rows)
      found = rows[[call.location.start_line, call.name.to_s]] or return false
      found.all? do |row|
        type = row.receiver_type or next false
        ITSELF.include?(call.name) ? wide?(type) : type.match?(CORE)
      end
    end

    # Whether each row of a call reached Kernel's raise, which gives no value.
    #: (Array[Parameters::Call]) -> bool
    def ends?(found) = !found.empty? && found.all? { ENDS.include?(_1.reached) }

    # Whether the arguments of a call give its block nothing with elements.
    #: (Prism::ArgumentsNode?) -> bool
    def plain?(arguments)
      (arguments&.arguments || []).all? do |node|
        case node
        when Prism::ArrayNode, Prism::HashNode then node.elements.empty?
        when Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode then true
        else false
        end
      end
    end

    # Whether a value goes only where a row or this rule speaks of its type:
    # it is asked for a method while its elements are untyped, is handed to one
    # with a type that names none, is written to a name, leaves the def, or is
    # only tested or dropped.
    # @rbs node: Prism::Node
    # @rbs above: Hash[Prism::Node, Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node], Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def used_wide?(node, above, rows)
      while (outer = above[node])
        case outer
        when Prism::CallNode
          return false unless outer.receiver.equal?(node)

          found = rows[[outer.location.start_line, outer.name.to_s]] or return false
          return found.all? { _1.receiver_type && wide?(_1.receiver_type) }
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
          # The write's own value goes on where the write stands.
          return false unless above[outer].is_a?(Prism::StatementsNode)

          statements = above[outer] #: Prism::StatementsNode
          return !statements.body.last.equal?(outer) || above[statements].is_a?(Prism::DefNode)
        when Prism::StatementsNode
          return true unless outer.body.last.equal?(node)
        when Prism::IfNode, Prism::UnlessNode
          return true if outer.predicate.equal?(node)
        when Prism::EmbeddedStatementsNode, Prism::DefNode, Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode then return true
        when Prism::CaseNode
          return false if outer.predicate.equal?(node)
        when Prism::WhenNode
          return false unless outer.statements.equal?(node)
        when Prism::ArgumentsNode then return use(node, above, rows, {}) != :typed
        when Prism::AssocNode
          return use(node, above, rows, {}) != :typed if above[outer].is_a?(Prism::KeywordHashNode)
        when Prism::ParenthesesNode, Prism::ElseNode, Prism::BeginNode, Prism::RescueNode, Prism::AndNode, Prism::OrNode, Prism::ArrayNode, Prism::HashNode
          # The value goes on to what is around it. A literal has the
          # elements' type in its own, which is asked there.
        else return false
        end
        node = outer
      end
      false
    end

    #: (String) -> String?
    def widen(text)
      # What an alias stands for is not in its name.
      return if text.match?(ALIAS)
      return text unless text.match?(/[\[{^]/)

      parsed = RBS::Parser.parse_type(text, require_eof: true) or return
      wide = widened(parsed)
      # The checker's own spelling stands where nothing changes.
      wide == parsed ? text : wide.to_s
    rescue RBS::ParsingError
      nil
    end

    #: (untyped) -> untyped
    def widened(type)
      any = RBS::Types::Bases::Any.new(location: nil, todo: false)
      case type
      when RBS::Types::ClassInstance, RBS::Types::Interface, RBS::Types::Alias
        return type if type.args.empty? || type.name.to_s.match?(FIXED)

        type.class.new(name: type.name, args: type.args.map { any }, location: nil)
      when RBS::Types::Tuple then RBS::Types::ClassInstance.new(name: RBS::TypeName.parse("::Array"), args: [any], location: nil)
      when RBS::Types::Record then RBS::Types::ClassInstance.new(name: RBS::TypeName.parse("::Hash"), args: [any, any], location: nil)
      else type.map_type { widened(_1) }
      end
    end
  end
end
