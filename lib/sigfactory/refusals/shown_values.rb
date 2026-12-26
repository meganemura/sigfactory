# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../handed_on"

module Sigfactory
  # What the text of a file shows of a value: the keys of a Hash and the
  # names that a String, a Symbol, or a list of them spells. It follows the
  # value back through branches, calls that keep or change names, a constant
  # of the file, a block's parameter over a list, and a local.
  #
  # A write of a local counts only where its value can reach the read: it
  # stands before the read, or in a loop or a block around both, no later
  # write on the same way stands between them, and it is not on a branch
  # that the read is not on. A block's own local is another one than a local
  # of the same name in the next block. A change of a Hash adds or takes
  # away what it names, and one that names nothing hides every key.
  #
  # A value that is handed on (HandedOn) may change where the text does not
  # show it, and so may a local that a lambda or a kept block writes, or
  # that one of them reads before a later write. `shared` says so, and what
  # the text shows of such a value may not be what it holds.
  #
  # What it shows is evidence and never the whole truth: a value may come
  # another way. Where it says `whole`, no other way was left out.
  #
  # It is pure: a node with the nodes around it in. It knows Prism and
  # nothing of types, files, or Rails.
  class ShownValues
    # keys are the keys of a Hash, or of the Hashes of a list, each with what
    # the text shows of the value under it. whole says that the text shows
    # every key and name, list that the value is an Array, none that it may
    # be nil, and known that the text shows where all of it comes from. fixed
    # says that nothing changes it in place, and shared that code which this
    # reading does not follow may have.
    Shown = Data.define(
      :keys, #: Hash[String, Shown]
      :names, #: Array[String]
      :whole, #: bool
      :list, #: bool
      :none, #: bool
      :known, #: bool
      :fixed, #: bool
      :shared #: bool
    )

    NONE = Shown.new(keys: {}, names: [], whole: true, list: false, none: false, known: true, fixed: true, shared: false).freeze #: Shown
    NOTHING = NONE.with(none: true).freeze #: Shown
    UNKNOWN = NOTHING.with(whole: false, known: false, fixed: false).freeze #: Shown

    # Calls that give back what their receiver holds.
    SAME = %i[dup clone freeze to_h to_a to_s to_sym symbolize_keys stringify_keys with_indifferent_access itself presence tap deep_dup].freeze #: Array[Symbol]
    # The ones that give the receiver itself, so a fixed one stays so.
    ITSELF = %i[to_h to_a to_sym itself presence tap].freeze #: Array[Symbol]
    # Calls of a String or a Symbol that Ruby answers the same for the same
    # text.
    TEXTS = %i[strip lstrip rstrip chomp downcase upcase capitalize swapcase].freeze #: Array[Symbol]
    # Calls that add the names of their arguments.
    ADDS = %i[merge deep_merge + |].freeze #: Array[Symbol]
    # Calls that add what their receiver lacks.
    DEFAULTS = %i[reverse_merge with_defaults reverse_merge! with_defaults!].freeze #: Array[Symbol]
    # Calls whose block gets each element of a list as its first parameter.
    EACH = %i[each map collect flat_map filter_map each_with_index each_with_object index_with index_by to_h select filter reject find detect any? all? none? sum group_by partition
              each_entry].freeze #: Array[Symbol]
    # Calls that are done with their block when they come back.
    DONE = (EACH + %i[times upto downto step loop tap then yield_self each_pair each_key each_value each_slice each_cons with_index with_object]).freeze #: Array[Symbol]

    # Changes of a local: what adds its arguments, what adds them to a list,
    # what takes names away, and any other that may do either.
    MERGED = %i[update merge! deep_merge!].freeze #: Array[Symbol]
    PUSHED = %i[<< push append prepend unshift concat].freeze #: Array[Symbol]
    TAKEN = %i[delete except! extract!].freeze #: Array[Symbol]
    KEPT = %i[symbolize_keys! stringify_keys!].freeze #: Array[Symbol]

    # Calls with no receiver that do not come back.
    ENDS = %i[raise fail throw exit exit! abort].freeze #: Array[Symbol]

    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # What happens to a local at a place: a write of the value at the end of
    # the path, or of one the text does not show, the same where it is nil
    # (`||=`) or is not (`&&=`), a change by the call there, and a read that
    # hands on the value or its parts.
    Event = Data.define(
      :kind, #: :write | :default | :replace | :change | :whole | :parts
      :at, #: Array[Prism::Node]
      :path #: Array[Prism::Node]?
    )

    # @rbs @handed: HandedOn

    # What the text shows of the value at the end of the path, which starts
    # at the program. The block says of a call whether it only reads its
    # arguments. A value that the text shows nothing of is not shared: there
    # is nothing to doubt.
    # @rbs path: Array[Prism::Node]
    # @rbs &reads: (Prism::CallNode) -> boolish
    #: (Array[Prism::Node]) { (Prism::CallNode) -> boolish } -> Shown
    def self.of(path, &reads)
      shown = new(HandedOn.new(&reads)).read(path, [])
      shown.known || shown.keys.any? || shown.names.any? ? shown : shown.with(shared: false)
    end

    # @rbs handed: HandedOn
    #: (HandedOn) -> void
    def initialize(handed)
      @handed = handed
    end

    # @rbs path: Array[Prism::Node]
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Array[Prism::Node]) -> Shown
    def read(path, seen)
      node = path.last
      case node
      when Prism::ParenthesesNode then below(path, node.body, seen)
      when Prism::StatementsNode, Prism::BlockNode then below(path, node.is_a?(Prism::BlockNode) ? node.body : node.body.last, seen)
      when Prism::IfNode then either(path, [node.statements, node.subsequent], seen)
      when Prism::UnlessNode then either(path, [node.statements, node.else_clause], seen)
      when Prism::ElseNode, Prism::WhenNode then below(path, node.statements, seen)
      when Prism::CaseNode then either(path, [*node.conditions, node.else_clause], seen)
      when Prism::BeginNode then either(path, [node.else_clause || node.statements, *node.rescue_clause], seen)
      when Prism::RescueNode then either(path, [node.statements, *node.subsequent], seen)
      when Prism::RescueModifierNode then either(path, [node.expression, node.rescue_expression], seen)
      when Prism::OrNode then otherwise(below(path, node.left, seen)) { below(path, node.right, seen) }
      when Prism::AndNode then below(path, node.right, seen)
      when Prism::LocalVariableWriteNode then below(path, node.value, seen)
      when Prism::LocalVariableReadNode then local(path, node, node.name, node.depth, seen)
      when Prism::ItLocalVariableReadNode then local(path, node, :it, 0, seen)
      when Prism::ConstantReadNode then constant(path, node, seen)
      when Prism::StringNode, Prism::SymbolNode then NONE.with(names: [node.unescaped.to_s])
      when Prism::NilNode then NOTHING
      when Prism::HashNode, Prism::KeywordHashNode then hash(path, node.elements, seen)
      when Prism::ArrayNode then join(node.elements.map { |one| below(path, one, seen) }).with(list: true, none: false, fixed: false)
      when Prism::SplatNode then below(path, node.expression, seen)
      when Prism::CallNode then call(path, node, seen)
      else UNKNOWN
      end
    end

    private

    # A branch that is not there gives nil.
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::Node?
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::Node?, Array[Prism::Node]) -> Shown
    def below(path, node, seen) = node ? read(path + [node], seen) : NOTHING

    # @rbs path: Array[Prism::Node]
    # @rbs nodes: Array[Prism::Node?]
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Array[Prism::Node?], Array[Prism::Node]) -> Shown
    def either(path, nodes, seen) = join(nodes.map { below(path, _1, seen) })

    # @rbs all: Array[Shown]
    #: (Array[Shown]) -> Shown
    def join(all)
      keys = {} #: Hash[String, Shown]
      all.each { |one| keys.update(one.keys) { |_, before, after| join([before, after]) } }
      Shown.new(keys: keys, names: all.flat_map(&:names).uniq, whole: all.all?(&:whole), list: all.any?(&:list), none: all.any?(&:none), known: all.all?(&:known), fixed: all.all?(&:fixed), shared: all.any?(&:shared))
    end

    # The first value, or the one the block gives where the first may be nil.
    # @rbs held: Shown
    # @rbs &other: () -> Shown
    #: (Shown) { () -> Shown } -> Shown
    def otherwise(held)
      return held unless held.none

      other = yield
      join([held, other]).with(none: other.none)
    end

    # @rbs path: Array[Prism::Node]
    # @rbs elements: Array[Prism::Node]
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Array[Prism::Node], Array[Prism::Node]) -> Shown
    def hash(path, elements, seen)
      pairs = elements.map do |pair|
        case pair
        when Prism::AssocNode then key(path + [pair], pair.key, pair.value, seen)
        when Prism::AssocSplatNode then pair.value ? below(path + [pair], pair.value, seen) : UNKNOWN
        else UNKNOWN
        end
      end
      added(NONE, pairs).with(none: false, fixed: false)
    end

    # A Hash with the value under the key, whose names are those the key
    # may have. `"customers.name"` names a column of another table.
    # @rbs path: Array[Prism::Node]
    # @rbs key: Prism::Node
    # @rbs value: Prism::Node?
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::Node, Prism::Node?, Array[Prism::Node]) -> Shown
    def key(path, key, value, seen)
      shown = below(path, key, seen)
      names = shown.names.reject { _1.include?(".") }
      held = below(path, value, seen)
      NONE.with(keys: names.to_h { [_1, held] }, whole: shown.whole && names.any? && names.size == shown.names.size, known: shown.known, shared: shown.shared || (held.shared && held.names.any?))
    end

    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::CallNode
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::CallNode, Array[Prism::Node]) -> Shown
    def call(path, node, seen)
      return UNKNOWN unless node.receiver

      held = below(path, node.receiver, seen)
      found = given_back(path, node, held, seen)
      found.with(fixed: node.name == :freeze || (held.fixed && ITSELF.include?(node.name)), shared: found.shared || (node.name == :tap && !node.block.nil?))
    end

    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::CallNode
    # @rbs held: Shown
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::CallNode, Shown, Array[Prism::Node]) -> Shown
    def given_back(path, node, held, seen)
      given = arguments(path, node, seen)
      block = node.block
      name = node.name
      return revalued(held) if name == :transform_values
      return block.nil? || name == :tap ? held : UNKNOWN if SAME.include?(name)
      return block.nil? && given.empty? && !held.list ? held.with(keys: {}, names: held.names.map { _1.public_send(name) }) : UNKNOWN if TEXTS.include?(name)
      return settled(added(held, given), [held, *given], block).with(none: false) if ADDS.include?(name)
      return added(join(given), [held]).with(none: false) if DEFAULTS.include?(name)

      case name
      when :compact then compacted(held)
      when :slice then only(held, given)
      when :except then without(held, given)
      when :map, :collect then mapped(path, held, block, seen)
      when :index_with then held.list ? held.with(keys: held.names.to_h { [_1, UNKNOWN] }, names: [], list: false, none: false) : UNKNOWN
      when :sample then given.empty? && held.list ? held.with(list: false) : UNKNOWN
      when :first, :last then given.empty? && held.list && held.whole && held.keys.empty? ? held.with(names: [held.names.public_send(name)].compact, list: false) : UNKNOWN
      else UNKNOWN
      end
    end

    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::CallNode
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::CallNode, Array[Prism::Node]) -> Array[Shown]
    def arguments(path, node, seen)
      list = node.arguments or return []
      list.arguments.map { |one| below(path + [list], one, seen) }
    end

    # The block gives each element, by its last value or by one method.
    # @rbs path: Array[Prism::Node]
    # @rbs held: Shown
    # @rbs block: Prism::Node?
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Shown, Prism::Node?, Array[Prism::Node]) -> Shown
    def mapped(path, held, block, seen)
      return below(path, block, seen).with(list: true, none: false, fixed: false) if block.is_a?(Prism::BlockNode)

      symbol = block.expression if block.is_a?(Prism::BlockArgumentNode)
      name = symbol.unescaped.to_sym if symbol.is_a?(Prism::SymbolNode)
      return UNKNOWN unless name && held.list
      return held if SAME.include?(name)

      TEXTS.include?(name) ? held.with(keys: {}, names: held.names.map { _1.public_send(name) }) : UNKNOWN
    end

    # The same keys with values that the text does not show.
    # @rbs held: Shown
    #: (Shown) -> Shown
    def revalued(held) = held.with(keys: held.keys.transform_values { UNKNOWN })

    # @rbs held: Shown
    #: (Shown) -> Shown
    def compacted(held) = left(held, held.keys.reject { _2 == NOTHING })

    # Some keys of a Hash. The checker's type of it still speaks of the
    # values that went away, so it is no longer whole.
    # @rbs held: Shown
    # @rbs keys: Hash[String, Shown]
    #: (Shown, Hash[String, Shown]) -> Shown
    def left(held, keys) = held.with(keys: keys, whole: held.whole && keys.size == held.keys.size)

    # A Hash with more keys, or a list with more elements. A key that is
    # written again loses its value, which the checker's type still holds.
    # @rbs held: Shown
    # @rbs given: Array[Shown]
    #: (Shown, Array[Shown]) -> Shown
    def added(held, given)
      all = join([held, *given])
      return all if all.list

      again = all.keys.size < [held, *given].sum { _1.keys.size }
      all.with(keys: given.reduce(held.keys) { |keys, one| keys.merge(one.keys) }, whole: all.whole && !again)
    end

    # A merge with a block asks it for the value of each key that more than
    # one of the Hashes has.
    # @rbs held: Shown
    # @rbs from: Array[Shown]
    # @rbs block: Prism::Node?
    #: (Shown, Array[Shown], Prism::Node?) -> Shown
    def settled(held, from, block)
      return held unless block

      held.with(keys: held.keys.to_h { |key, one| [key, from.count { _1.keys.key?(key) } > 1 ? UNKNOWN : one] })
    end

    # @rbs held: Shown
    # @rbs given: Array[Shown]
    #: (Shown, Array[Shown]) -> Shown
    def only(held, given)
      named = join(given)
      named.whole ? left(held, held.keys.slice(*named.names)) : UNKNOWN
    end

    # @rbs held: Shown
    # @rbs given: Array[Shown]
    #: (Shown, Array[Shown]) -> Shown
    def without(held, given)
      named = join(given)
      return UNKNOWN unless named.whole
      return left(held, held.keys.except(*named.names)) unless held.list

      held.with(names: held.names - named.names)
    end

    # What the file writes to a constant of the name. Any code may change it
    # unless it is frozen.
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::ConstantReadNode
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::ConstantReadNode, Array[Prism::Node]) -> Shown
    def constant(path, node, seen)
      return NONE if seen.any? { _1.equal?(node) }

      written = paths(path.take(1)).select { |one| (last = one.last).is_a?(Prism::ConstantWriteNode) && last.name == node.name }
      written.empty? ? UNKNOWN : handed_on(join(written.map { |one| below(one, (_ = one.last).value, seen + [node]) }), :whole)
    end

    # @rbs path: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Array[Prism::Node]]
    def paths(path) = [path, *(_ = path.last).compact_child_nodes.flat_map { paths(path + [_1]) }]

    # A local at a read. A read that is met again on its own way, as in
    # `row = row.merge(...)` in a loop, adds nothing.
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs depth: Integer
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Prism::Node, Symbol, Integer, Array[Prism::Node]) -> Shown
    def local(path, node, name, depth, seen)
      return NONE if seen.any? { _1.equal?(node) }

      seen += [node]
      events, over, from = reaching(path, name, depth)
      start = if from then NONE
      else over ? parameter(over, name, seen) : UNKNOWN #: Shown
      end
      held = events.reduce(start) do |shown, event|
        found = happened(shown, event, seen)
        found.with(shared: found.shared || shown.shared)
      end
      held = handed_on(held, @handed.way(path))
      elsewhere?(path, name, depth, from || 1) ? handed_on(held, :whole) : held
    end

    # @rbs held: Shown
    # @rbs event: Event
    # @rbs seen: Array[Prism::Node]
    #: (Shown, Event, Array[Prism::Node]) -> Shown
    def happened(held, event, seen)
      at = event.path
      case event.kind
      when :write then join([held, at ? read(at, seen) : UNKNOWN])
      when :default then otherwise(held) { read(at || [], seen) }
      when :replace then held.none ? join([read(at || [], seen), NOTHING]) : read(at || [], seen)
      when :change then changed(held, at || [], seen)
      else handed_on(held, event.kind)
      end
    end

    # The value after it went another way too: the whole of it, or what it
    # holds, which counts where that is another Hash or a list, or a text
    # that a call made.
    # @rbs held: Shown
    # @rbs way: (:whole | :parts)?
    #: (Shown, (:whole | :parts)?) -> Shown
    def handed_on(held, way)
      changes = case way
      when :whole then !held.fixed
      when :parts then held.list ? held.keys.any? : held.keys.values.any? { !_1.fixed && (_1.list || _1.names.any? || _1.keys.any?) }
      end
      changes ? held.with(shared: true) : held
    end

    # Whether something happens to the local at another time than the text
    # says: in a lambda or a kept block that does not hold the read, or, where
    # one that does was entered after the last sure write, anywhere after it.
    # So does a change in a later argument of the call that is given the
    # value: it runs before the call. from is where in the path the last sure
    # write stands.
    # @rbs path: Array[Prism::Node]
    # @rbs name: Symbol
    # @rbs depth: Integer
    # @rbs from: Integer
    #: (Array[Prism::Node], Symbol, Integer, Integer) -> bool
    def elsewhere?(path, name, depth, from)
      home = home(path, depth)
      entered = (path[[from, home].max..] || []).find { kept?(path, _1) }
      over = entered.location.end_offset if entered
      all = (_ = path.fetch(home - 1)).compact_child_nodes.flat_map { maybe(path.take(home), _1, name, 0) } #: Array[Event]
      all.any? do |event|
        next true if event.at.drop(home).any? { |one| kept?(event.at, one) && path.none? { _1.equal?(one) } }

        starts = (_ = event.at.last).location.start_offset #: Integer
        (over && starts >= over) || (event.kind == :change && beside?(path, event.at, starts, from))
      end
    end

    # How many nodes of the path stand at or above the one that owns the local.
    # @rbs path: Array[Prism::Node]
    # @rbs depth: Integer
    #: (Array[Prism::Node], Integer) -> Integer
    def home(path, depth)
      (path.size - 1).downto(1) do |at|
        above = path.fetch(at - 1)
        return at if SCOPES.include?(above.class)
        next unless above.is_a?(Prism::BlockNode) || above.is_a?(Prism::LambdaNode)
        return at if depth.zero?

        depth -= 1
      end
      1
    end

    # Whether the node of the path is a lambda, or a block of a call that may
    # keep it. A lazy list runs its blocks later.
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::Node
    #: (Array[Prism::Node], Prism::Node) -> bool
    def kept?(path, node)
      return true if node.is_a?(Prism::LambdaNode)
      return false unless node.is_a?(Prism::BlockNode)

      at = path.index { _1.equal?(node) } || 0
      call = path[at - 1]
      !call.is_a?(Prism::CallNode) || !DONE.include?(call.name) || lazy?(call.receiver)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def lazy?(node) = node.is_a?(Prism::CallNode) && (node.name == :lazy || lazy?(node.receiver))

    # Whether the place is in a later part of a call or a literal that holds
    # the end of the path.
    # @rbs path: Array[Prism::Node]
    # @rbs at: Array[Prism::Node]
    # @rbs starts: Integer
    # @rbs from: Integer
    #: (Array[Prism::Node], Array[Prism::Node], Integer, Integer) -> bool
    def beside?(path, at, starts, from)
      shared = path.zip(at).take_while { |one, other| one.equal?(other) }.size
      above = path[shared - 1]
      return false unless shared < path.size && shared >= from && starts >= (_ = path.last).location.end_offset

      above.is_a?(Prism::CallNode) || above.is_a?(Prism::ArgumentsNode) || above.is_a?(Prism::ArrayNode) || above.is_a?(Prism::HashNode) || above.is_a?(Prism::KeywordHashNode)
    end

    # What a change leaves: `row[:name] = text`, `row.delete(:name)`.
    # @rbs held: Shown
    # @rbs path: Array[Prism::Node]
    # @rbs seen: Array[Prism::Node]
    #: (Shown, Array[Prism::Node], Array[Prism::Node]) -> Shown
    def changed(held, path, seen)
      node = path.last
      return join([held, below(path, node.value, seen)]) if node.is_a?(Prism::LocalVariableOperatorWriteNode)

      name = node.is_a?(Prism::CallNode) ? node.name : :[]=
      return compacted(held) if name == :compact!
      return revalued(held) if name == :transform_values!

      list = (_ = node).arguments #: Prism::ArgumentsNode?
      return UNKNOWN unless list

      if %i[[]= store].include?(name)
        index = list.arguments.fetch(0)
        return added(held, [key(path + [list], index, list.arguments[1], seen)]).with(none: false) if node.is_a?(Prism::CallNode)

        # `row[:name] ||= text` leaves what is there.
        return added(key(path, index, (_ = node).value, seen), [held]).with(none: false)
      end

      given = arguments(path, _ = node, seen)
      if MERGED.include?(name) then settled(added(held, given), [held, *given], (_ = node).block)
      elsif DEFAULTS.include?(name) then added(join(given), [held])
      elsif PUSHED.include?(name) then held.list ? join([held, *given]) : UNKNOWN
      elsif TAKEN.include?(name) then without(held, given)
      elsif name == :slice! then only(held, given)
      else UNKNOWN
      end
    end

    # The first parameter of a block that gets each element of a list: the
    # path ends with the block.
    # @rbs path: Array[Prism::Node]
    # @rbs name: Symbol
    # @rbs seen: Array[Prism::Node]
    #: (Array[Prism::Node], Symbol, Array[Prism::Node]) -> Shown
    def parameter(path, name, seen)
      block = path.last
      call = path[-2]
      return UNKNOWN unless block.is_a?(Prism::BlockNode) && call.is_a?(Prism::CallNode) && EACH.include?(call.name)

      held = below(path[0...-1] || [], call.receiver, seen)
      return UNKNOWN unless first?(block.parameters, name) && call.receiver && held.list

      # The list gives its elements to the block, which may reach them by the
      # list's own name too.
      list = call.receiver
      inside = list.is_a?(Prism::LocalVariableReadNode) && maybe(path[0...-1] || [], block, list.name, list.depth).any?
      handed_on(held.with(list: false), inside ? :whole : nil)
    end

    # @rbs given: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def first?(given, name)
      case given
      when Prism::BlockParametersNode
        first = given.parameters&.requireds&.first
        first.is_a?(Prism::RequiredParameterNode) && first.name == name
      when Prism::NumberedParametersNode then name == :_1
      when Prism::ItParametersNode then name == :it
      else false
      end
    end

    # What reaches a read of the local, in order, the block whose own local
    # it is where no write is sure to come before the read, and where in the
    # path one is.
    # @rbs path: Array[Prism::Node]
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Symbol, Integer) -> [Array[Event], Array[Prism::Node]?, Integer?]
    def reaching(path, name, depth)
      found = [] #: Array[Event]
      (path.size - 1).downto(1) do |at|
        above = path[0...at] || []
        parent = above.fetch(-1)
        block = parent.is_a?(Prism::BlockNode) || parent.is_a?(Prism::LambdaNode)
        return [found, above, nil] if block && depth.zero?
        return [found, nil, nil] if SCOPES.include?(parent.class)

        events, sure = before(above, path.fetch(at), name, depth)
        found = events + found
        return [found, nil, at] if sure

        depth -= 1 if block
      end
      [found, nil, nil]
    end

    # What runs in the node at the end of the path before its child does.
    # In a loop and a block, all of it may.
    # @rbs path: Array[Prism::Node]
    # @rbs child: Prism::Node
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Prism::Node, Symbol, Integer) -> [Array[Event], bool]
    def before(path, child, name, depth)
      node = path.last
      flows = ->(*nodes) { nodes.map { |one| one && !one.equal?(child) ? flow(path + [one], name, depth) : [[], false] } } #: ^(*Prism::Node?) -> Array[[Array[Event], bool]]
      case node
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode then in_order(flows.(node.predicate))
      when Prism::WhenNode, Prism::InNode, Prism::ElseNode, Prism::RescueNode, Prism::EnsureNode then [[], false]
      when Prism::BeginNode
        return [[], false] if child.equal?(node.statements)

        ran = flows.(node.statements)
        child.equal?(node.else_clause) ? in_order(ran) : [maybe(path, node.statements, name, depth), false]
      when Prism::RescueModifierNode then [child.equal?(node.expression) ? [] : maybe(path, node.expression, name, depth), false]
      when Prism::BlockNode, Prism::LambdaNode then [maybe(path, node.body, name, depth), false]
      when Prism::WhileNode, Prism::UntilNode then [maybe(path, node.statements, name, depth) + maybe(path, node.predicate, name, depth), false]
      when Prism::ForNode
        return [[], false] unless child.equal?(node.statements)

        index = flow(path + [node.index], name, depth)
        index.last ? index : [maybe(path, node.statements, name, depth), false]
      when Prism::MultiWriteNode then in_order(child.equal?(node.value) ? [] : flows.(node.value))
      else in_order(flows.(*(_ = node).compact_child_nodes.take_while { !_1.equal?(child) }))
      end
    end

    # All that a node may do to the local, where it may run in part or more
    # than once: `break` and an error leave after any of its writes.
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Prism::Node?, Symbol, Integer) -> Array[Event]
    def maybe(path, node, name, depth)
      return [] if node.nil? || SCOPES.include?(node.class)

      path += [node]
      inside = node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) ? depth + 1 : depth
      children = node.is_a?(Prism::MultiWriteNode) ? [node.value] : node.compact_child_nodes #: Array[Prism::Node]
      children.flat_map { maybe(path, _1, name, inside) } + own(path, name, depth).first
    end

    # What the node at the end of the path does by itself.
    # @rbs path: Array[Prism::Node]
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Symbol, Integer) -> [Array[Event], bool]
    def own(path, name, depth)
      node = path.last
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        return write(path, node) if node.name == name && node.depth == depth
      when Prism::LocalVariableReadNode
        way = @handed.way(path) if node.name == name && node.depth == depth
        return [[Event.new(kind: way, at: path, path: nil)], false] if way
      when Prism::LocalVariableTargetNode
        return [[Event.new(kind: :write, at: path, path: nil)], true] if node.name == name && node.depth == depth
      when Prism::MultiWriteNode then return targets(path, node, name, depth)
      when Prism::CallNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode
        return [[Event.new(kind: :change, at: path, path: path)], false] if changes?(node, name, depth)
      end
      [[], false]
    end

    # What the node at the end of the path does to the local in the end, and
    # whether nothing from before it is left: a write is sure to run, or the
    # code after it never does.
    # @rbs path: Array[Prism::Node]
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Symbol, Integer) -> [Array[Event], bool]
    def flow(path, name, depth)
      node = path.last
      return [[], false] if node.nil? || SCOPES.include?(node.class)

      into = ->(child) { child ? flow(path + [child], name, depth) : [[], false] } #: ^(Prism::Node?) -> [Array[Event], bool]
      case node
      when Prism::IfNode then in_order([into.(node.predicate), one_of([into.(node.statements), into.(node.subsequent)])])
      when Prism::UnlessNode then in_order([into.(node.predicate), one_of([into.(node.statements), into.(node.else_clause)])])
      when Prism::CaseNode, Prism::CaseMatchNode then in_order([into.(node.predicate), one_of([*node.conditions, node.else_clause].map(&into))])
      when Prism::AndNode, Prism::OrNode then in_order([into.(node.left), [into.(node.right).first, false]])
      when Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::BlockNode, Prism::LambdaNode then [maybe(path[0...-1] || [], node, name, depth), false]
      when Prism::RescueModifierNode then one_of([into.(node.expression), in_order([[maybe(path, node.expression, name, depth), false], into.(node.rescue_expression)])])
      when Prism::BeginNode then begins(path, node, name, depth)
      when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode then [[], true]
      when Prism::MultiWriteNode then in_order([into.(node.value), own(path, name, depth)])
      else
        ran = in_order(node.compact_child_nodes.map(&into))
        ends = node.is_a?(Prism::CallNode) && node.receiver.nil? && ENDS.include?(node.name)
        ends ? [[], true] : in_order([ran, own(path, name, depth)])
      end
    end

    # A body that a rescue follows may have run in part.
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::BeginNode
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Prism::BeginNode, Symbol, Integer) -> [Array[Event], bool]
    def begins(path, node, name, depth)
      into = ->(child) { child ? flow(path + [child], name, depth) : [[], false] } #: ^(Prism::Node?) -> [Array[Event], bool]
      ways = [in_order([into.(node.statements), into.(node.else_clause)])]
      ran = maybe(path, node.statements, name, depth)
      rescues(node).each { ways << in_order([[ran, false], into.(_1.reference), into.(_1.statements)]) }
      in_order([one_of(ways), into.(node.ensure_clause)])
    end

    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::LocalVariableWriteNode | Prism::LocalVariableOrWriteNode | Prism::LocalVariableAndWriteNode | Prism::LocalVariableOperatorWriteNode
    #: (Array[Prism::Node], Prism::LocalVariableWriteNode | Prism::LocalVariableOrWriteNode | Prism::LocalVariableAndWriteNode | Prism::LocalVariableOperatorWriteNode) -> [Array[Event], bool]
    def write(path, node)
      if node.is_a?(Prism::LocalVariableOperatorWriteNode)
        added = %i[+ |].include?(node.binary_operator)
        return [[Event.new(kind: added ? :change : :write, at: path, path: added ? path : nil)], !added]
      end

      kind = case node
      when Prism::LocalVariableOrWriteNode then :default
      when Prism::LocalVariableAndWriteNode then :replace
      else :write
      end #: :write | :default | :replace
      way = @handed.way(path)
      written = [Event.new(kind: kind, at: path, path: path + [node.value])] #: Array[Event]
      written << Event.new(kind: way, at: path, path: nil) if way
      [written, node.is_a?(Prism::LocalVariableWriteNode)]
    end

    # `attributes, rest = { name: text }, 3`
    # @rbs path: Array[Prism::Node]
    # @rbs node: Prism::MultiWriteNode
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (Array[Prism::Node], Prism::MultiWriteNode, Symbol, Integer) -> [Array[Event], bool]
    def targets(path, node, name, depth)
      value = node.value
      elements = value.is_a?(Prism::ArrayNode) && value.elements.none?(Prism::SplatNode) ? value.elements : [] #: Array[Prism::Node]
      at = node.lefts.index { _1.is_a?(Prism::LocalVariableTargetNode) && _1.name == name && _1.depth == depth }
      element = elements[at] if at
      return [[Event.new(kind: :write, at: path, path: path + [value, element])], true] if element

      in_order([*node.lefts, node.rest, *node.rights].compact.map { flow(path + [_1], name, depth) })
    end

    # @rbs node: Prism::BeginNode
    #: (Prism::BeginNode) -> Array[Prism::RescueNode]
    def rescues(node)
      found = [node.rescue_clause].compact #: Array[Prism::RescueNode]
      while (one = found.last&.subsequent)
        found << one
      end
      found
    end

    # @rbs node: untyped
    # @rbs name: Symbol
    # @rbs depth: Integer
    #: (untyped, Symbol, Integer) -> bool
    def changes?(node, name, depth)
      read = node.receiver
      return false unless read.is_a?(Prism::LocalVariableReadNode) && read.name == name && read.depth == depth
      return true unless node.is_a?(Prism::CallNode)

      HandedOn::CHANGES.match?(node.name) && !KEPT.include?(node.name)
    end

    # @rbs flows: Array[[Array[Event], bool]]
    #: (Array[[Array[Event], bool]]) -> [Array[Event], bool]
    def in_order(flows)
      held = [] #: Array[Event]
      flows.each { |events, over| held = over ? events : held + events }
      [held, flows.any?(&:last)]
    end

    # @rbs flows: Array[[Array[Event], bool]]
    #: (Array[[Array[Event], bool]]) -> [Array[Event], bool]
    def one_of(flows) = [flows.flat_map(&:first), flows.all?(&:last)]
  end
end
