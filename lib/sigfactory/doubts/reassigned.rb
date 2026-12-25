# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the lines of the defs whose result may read a
  # local the checker does not follow out, and the lines of the calls and
  # instance variable writes around each read of such a local. The checker keeps the type of a
  # local's first write past a write in a block, a lambda, a loop, a
  # rescue, or an ensure, and reports nothing, so `x = nil; items.each {
  # |i| x = i }; x` reads as nil. Results leaves such a def untyped, and
  # Workspace leaves untyped a value written to an instance variable or
  # passed to a method on a line around such a read. It knows Prism and
  # nothing of Steep, files, or Rails.
  #
  # The check is on the text, not on the checker's diagnostics: the checker
  # accepts the body at the wrong type without a word. It is wider than the
  # result's flow: a def that reads such a local anywhere counts, since a
  # value built from it, such as `[x]`, carries the same wrong type.
  module Reassigned
    # The nodes that open a scope of their own: what is written in them is
    # not a local of the def around them.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # The writes of a local that the walk counts, each with its depth.
    WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
              Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The nodes that carry a value on to a call's argument, a block, or an instance
    # variable: what the checker reports a type for at the node's first line.
    CARRIERS = [Prism::CallNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode,
                Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The writes that also read the local.
    READ_WRITES = [Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The writes that leave some values of the local where they are.
    KEEPS = { Prism::LocalVariableOrWriteNode => :truthy, Prism::LocalVariableAndWriteNode => :falsy }.freeze #: Hash[singleton(Prism::Node), Symbol]

    # The types that say nothing of what the value holds: one of Ruby's plain
    # values, or an object by its class alone, as a record is, saved or not.
    SINGLE = /\A(?:nil|bool|true|false|::[A-Z]\w*(?:::[A-Z]\w*)*|\(?(?<record>::[A-Z]\w*(?:::[A-Z]\w*)*) & \k<record>::_Unsaved\)?)\z/ #: Regexp

    # The nodes that may run a part of what they hold, and the ones by which
    # that part may not come to its end.
    BRANCHES = [Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::AndNode, Prism::OrNode, Prism::RescueModifierNode, Prism::BeginNode].freeze #: Array[singleton(Prism::Node)]
    LEAVES = [Prism::CallNode, Prism::ReturnNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode].freeze #: Array[singleton(Prism::Node)]

    # A local of the def, or of one block or lambda in it, by the frame that
    # holds it: the def's is 0, and two blocks may each hold one of a name.
    Local = Data.define(
      :name, #: Symbol
      :frame #: Integer
    )

    # One frame around a node: again says that the node may run after the
    # code of the frame that follows it in the text has run, or again. last
    # is where the block or the lambda ends in the text, 0 for the def.
    Frame = Data.define(
      :id, #: Integer
      :again, #: bool
      :last #: Integer
    )

    # The frames around the body of a def.
    BODY = [Frame.new(id: 0, again: false, last: 0)].freeze #: Array[Frame]

    # The nodes through which both checkers were seen to follow a write of a
    # local. In any other node the write counts as one they do not follow:
    # Steep reads none in an interpolation, and neither reads one in the
    # value of a class variable's write or in a `case` with `in`, and Steep
    # reads none in a block argument.
    FOLLOWED = [
      Prism::StatementsNode, Prism::ParenthesesNode, Prism::ArgumentsNode, Prism::CallNode, Prism::ReturnNode,
      Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::AndNode, Prism::OrNode, Prism::CaseNode,
      Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::AssocSplatNode, Prism::SplatNode, Prism::RangeNode,
      Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
      Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode,
      Prism::GlobalVariableWriteNode, Prism::MultiWriteNode, Prism::MultiTargetNode,
      Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode,
      Prism::YieldNode, Prism::SuperNode
    ].freeze #: Array[singleton(Prism::Node)]

    # What one def does with its locals: each local's writes, as whether the
    # write runs where the checker does not follow it, and the locals it
    # reads.
    class Locals
      attr_accessor :closure_default #: bool
      attr_reader :writes #: Hash[Local, Array[Write]]
      # Each read, with the first lines of the nodes around it in the def.
      attr_reader :reads #: Hash[Local, Array[Array[Integer]]]
      # The parameters of the def and of its blocks: a caller wrote each
      # before the first write in the text.
      attr_reader :parameters #: Set[Local]
      # How many frames the walk has opened.
      attr_accessor :frames #: Integer
      # The targets of a multiple assignment whose value is not an array
      # literal: the checker gives the first target the whole value of a
      # type that is no tuple and every other target nil, so
      # `a, b = text.scan(re).first` reads b as nil, and `b.to_i` as 0.
      attr_reader :spread #: Set[Local]
      # Where the first block or lambda ends that reads the local of a frame
      # around it. Code may keep it and run it after a write that follows it,
      # and the checker reads its body with the type from before that write.
      attr_reader :captured #: Hash[Local, Integer]

      #: () -> void
      def initialize
        @closure_default = false
        @writes = Hash.new { |hash, key| hash[key] = [] }
        @reads = Hash.new { |hash, key| hash[key] = [] }
        @spread = Set.new
        @captured = {}
        @parameters = Set.new
        @frames = 0
      end

      # The locals read that are written more than once, once where the
      # checker does not follow the write, or that a multiple assignment
      # spreads a value over that is no array literal.
      #: () -> Array[Local]
      def unfollowed
        @writes.filter_map do |local, writes|
          local if (writes.any? { !_1.cuts.empty? || !_1.keeps.nil? && kept?(local, _1) } || past?(local)) && @reads.key?(local)
        end
      end

      # Whether the checker does not follow a write of the local, or gives it
      # a wrong type, whatever a rescue cuts short.
      #: (Local) -> bool
      def past?(local)
        writes = @writes.fetch(local)
        ((writes.size > 1 || @parameters.include?(local)) && writes.any?(&:again)) || @spread.include?(local) || outrun?(local)
      end

      # Whether a `||=` or a `&&=` may leave a value of another write there.
      #: (Local, Write) -> bool
      def kept?(local, write) = @parameters.include?(local) || @writes.fetch(local).any? { _1.offset < write.offset }

      # Notes the writes of a body that a rescue may cut short: after it, a
      # local may hold what any write of the body gave it, and the checker
      # joins only the last one with what the local held before. It does not
      # join one in a branch that never comes to its end (Reassigned.dropped).
      # @rbs body: Prism::Node?
      #: (Prism::Node?) -> void
      def cut(body)
        return unless body

        from, to = body.location.start_offset, body.location.end_offset
        dropped = Reassigned.dropped(body)
        @writes.each_value do |writes|
          writes.map! { |write| dropped.include?(write.offset) ? write.with(again: true) : write }
          *early, last = writes.select { _1.offset.between?(from, to) }.sort_by(&:offset)
          next if last.nil? || early.empty?

          place = Place.new(line: last.line, column: last.column)
          writes.map! { |write| early.include?(write) ? write.with(cuts: [*write.cuts, place]) : write }
        end
      end

      # Whether a write follows a block or a lambda that reads the local.
      #: (Local) -> bool
      def outrun?(local)
        last = @captured.fetch(local, nil)
        !last.nil? && @writes.fetch(local).any? { _1.offset > last }
      end

      # Notes the defaults of a block's parameters as writes that no checker
      # follows: `[1].each { |a, b = "s"| b }` leaves b to its default, and
      # the checker gives it the type of what the call yields there, nil.
      # @rbs list: Prism::Node?
      # @rbs frame: Integer
      #: (Prism::Node?, Integer) -> void
      def default(list, frame)
        return unless list.is_a?(Prism::BlockParametersNode)

        (list.parameters&.optionals || []).each do |node|
          start = node.location
          @writes[Local.new(name: node.name, frame: frame)] << Write.new(again: true, line: start.start_line, column: start.start_character_column, offset: start.start_offset, target: true, cuts: [], keeps: nil)
        end
      end

      # Notes the names that a parameter list writes in a frame.
      # @rbs list: Prism::Node?
      # @rbs frame: Integer
      #: (Prism::Node?, Integer) -> void
      def take(list, frame)
        queue = [list].compact #: Array[Prism::Node]
        while (node = queue.pop)
          case node
          when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
               Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
            name = node.name
            @parameters << Local.new(name: name, frame: frame) if name
          when Prism::ParametersNode, Prism::BlockParametersNode, Prism::MultiTargetNode, Prism::SplatNode
            queue.concat(node.compact_child_nodes)
          end
        end
      end
    end

    # One write of a local: whether it may run after the code that follows
    # it, where it starts (the line, and the column in characters, as the
    # checker counts it), whether it is a target, as of a multiple
    # assignment, whose value is no one node, and the last write of each body
    # around it that a rescue may cut short between the two. keeps says which
    # values of the local the write leaves there: `:truthy` for `||=`, `:falsy`
    # for `&&=`, nil for a write that replaces every value.
    Write = Data.define(
      :again, #: bool
      :line, #: Integer
      :column, #: Integer
      :offset, #: Integer
      :target, #: bool
      :cuts, #: Array[Place]
      :keeps #: Symbol?
    )

    # Where a write starts.
    Place = Data.define(
      :line, #: Integer
      :column #: Integer
    )

    # One such local of a def: the def's first and last lines, the local's
    # name, its first write where the def writes it once where the checker
    # follows the write and that write comes first, nil otherwise, its other
    # writes, the first lines of the calls and the writes of instance
    # variables around its reads, and whether a write runs where the checker
    # does not follow it. Without one, the local is wrong only by the type the
    # checker gives a write it follows. cuts holds each write that a rescue may
    # leave as the last one, with the write whose type the checker takes in its
    # place, and short says that the local is wrong by nothing else. kept holds
    # each write before a `||=` or a `&&=`, nil for the value of a parameter,
    # with that write and the values it leaves there: after `a = x`, the
    # checker reads `a ||= y` as `a = y`.
    Check = Data.define(
      :line, #: Integer
      :last, #: Integer
      :name, #: String
      :first, #: Place?
      :again, #: Array[Place]
      :same, #: Array[Place]
      :lines, #: Set[Integer]
      :late, #: bool
      :cuts, #: Array[[Place, Place]]
      :kept, #: Array[[Place?, Place, Symbol]]
      :short #: bool
    )

    # The type the checker gave the value of one write of a local. loose
    # says that the checker typed the value while a part of it is untyped,
    # as a branch of an if or an element of a hash literal, which the
    # checker's type leaves out: type is then untyped.
    LocalWrite = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :name, #: String
      :type, #: String
      :loose #: bool
    )

    class LocalWrite
      # @rbs path: String
      # @rbs line: Integer
      # @rbs column: Integer
      # @rbs name: String
      # @rbs type: String
      # @rbs loose: bool
      #: (path: String, line: Integer, column: Integer, name: String, type: String, ?loose: bool) -> void
      def initialize(path:, line:, column:, name:, type:, loose: false) = super
    end

    # The defs a text holds such a local in, by their first lines, and the
    # first lines of the calls and the writes of instance variables around
    # each read of one.
    # `bodies` holds such lines around the reads in the body of a class, or at
    # the top of the text, with the blocks there, as a test's: no def holds
    # them.
    Found = Data.define(
      :defs, #: Array[Integer]
      :lines, #: Set[Integer]
      :checks, #: Array[Check]
      :bodies #: Set[Integer]
    )

    # The lines of the defs in text whose result may read such a local.
    # @rbs text: String
    #: (String) -> Array[Integer]
    def self.defs(text) = scan(text).defs

    # The locals of a body that is no def, such as a block Ruby makes a
    # method of, that the checker keeps at the type of a first write past
    # a write it does not follow, as scan says for a def.
    # @rbs body: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def self.unfollowed_in(body)
      locals = Locals.new
      walk(body, BODY, false, locals, [])
      locals.unfollowed.map(&:name).uniq
    end

    # @rbs text: String
    #: (String) -> Found
    def self.scan(text)
      none = Found.new(defs: [], lines: Set.new, checks: [], bodies: Set.new)
      return none unless text.match?(/\bdef\b|\bdo\b|\{/)

      result = Trees.parse(text)
      return none unless result.success?

      defs = [] #: Array[Integer]
      lines = Set.new #: Set[Integer]
      checks = [] #: Array[Check]
      bodies = Set.new #: Set[Integer]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        bodies.merge(around_reads(node))
        next unless node.is_a?(Prism::DefNode)

        # A default runs only on omission. A local it writes can keep
        # another value when the argument is supplied. The checker may
        # take the write as unconditional, even through copies or later
        # defaults. No single local-write record proves both paths.
        params = node.parameters
        conditional = false
        if params && (!params.optionals.empty? || params.keywords.any? { _1.is_a?(Prism::OptionalKeywordParameterNode) })
          bindings = Locals.new
          walk(params, [Frame.new(id: 0, again: true, last: 0)], false, bindings, [])
          conditional = bindings.closure_default || bindings.writes.keys.any? { _1.frame.zero? }
        end

        body = node.body
        locals = Locals.new
        locals.take(params, 0)
        walk(body, BODY, retried?(node), locals, []) if body && !conditional
        if conditional || locals.closure_default
          first = node.location.start_line
          last = node.location.end_line
          affected = (first..last).to_set
          defs << first
          lines.merge(affected)
          checks << Check.new(line: first, last: last, name: ANY.to_s, first: nil, again: [], same: [], lines: affected, late: true, cuts: [], kept: [], short: false)
          next
        end
        next unless body

        unfollowed = locals.unfollowed
        next if unfollowed.empty?

        defs << node.location.start_line
        tested = tested(body)
        unfollowed.each do |local|
          around = Set.new #: Set[Integer]
          # The checker carries the type through a copy too, as `y = x` or
          # `[x].each { |y| ... }`.
          names = copied(body, [local.name])
          locals.reads.each { |read, each| each.each { around.merge(_1) } if read == local || (read.name != local.name && names.include?(read.name)) }
          lines.merge(around)
          checks << check(node, local.name, locals.writes.fetch(local), around, tested, given: locals.parameters.include?(local), outrun: locals.outrun?(local), short: !locals.past?(local))
        end
      end
      Found.new(defs: defs.sort, lines: lines, checks: checks.sort_by { [_1.line, _1.name] }, bodies: bodies)
    end

    # The lines around the reads of such a local in the body of a class or a
    # module, or at the top of a text. A block there closes over a local that
    # the body writes again after it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Set[Integer]
    def self.around_reads(node)
      body = case node
      when Prism::ProgramNode then node.statements
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then node.body
      end
      found = Set.new #: Set[Integer]
      return found unless body

      locals = Locals.new
      walk(body, BODY, false, locals, [])
      locals.unfollowed.each { |local| locals.reads.fetch(local).each { found.merge(_1) } }
      found
    end
    private_class_method :around_reads

# The defs that read a local with a loose write (LocalWrite#loose), at
# places, and the first lines of the calls and the writes of instance
# variables around each read. The checker carries the type it gave
# the write, which leaves out what the untyped part can be, to every
# read, so a value built from one is as wrong as the local. checks holds
# the loose locals themselves, without their copies: with such a local
# untyped, the checker takes a copy as untyped by itself.
# @rbs text: String
# @rbs places: Set[[Integer, Integer]]
#: (String, Set[[Integer, Integer]]) -> Found
def self.loose(text, places)
  none = Found.new(defs: [], lines: Set.new, checks: [], bodies: Set.new)
  return none if places.empty?

  result = Trees.parse(text)
  return none unless result.success?

  defs = [] #: Array[Integer]
  lines = Set.new #: Set[Integer]
  checks = [] #: Array[Check]
  queue = [result.value] #: Array[Prism::Node]
  while (node = queue.pop)
    queue.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::DefNode) && node.body

    locals = Locals.new
    walk(node.body, BODY, retried?(node), locals, [])
    held = locals.writes.filter_map { |local, writes| local.name if writes.any? { places.include?([_1.line, _1.column]) } }.uniq
    names = copied(node.body, held)
    reads = locals.reads.select { |local, _| names.include?(local.name) }.values.flatten(1)
    next if reads.empty?

    defs << node.location.start_line
    around = reads.reduce(Set.new) { |all, each| all.merge(each) } #: Set[Integer]
    lines.merge(around)
    checks.concat(held.map { Check.new(line: node.location.start_line, last: node.location.end_line, name: _1.to_s, first: nil, again: [], same: [], lines: around, late: false, cuts: [], kept: [], short: false) })
  end
  Found.new(defs: defs.sort, lines: lines, checks: checks, bodies: Set.new)
end

    # The locals of a body that may hold what a loose local holds: the loose
    # ones, and each one a write gives a value that reads one of them, as
    # `copy = data`. The checker carries the smaller type through the copy
    # too. A name is a name here, whatever block writes it, which can only
    # leave more untyped.
    # @rbs body: Prism::Node
    # @rbs names: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> Array[Symbol]
    def self.copied(body, names)
      return names if names.empty?

      writes = [] #: Array[[Symbol, Set[Symbol]]]
      queue = [body] #: Array[Prism::Node]
      while (node = queue.pop)
        next if SCOPES.any? { node.is_a?(_1) }

        queue.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          names_in = [node.name] #: Array[Symbol]
          values = [node.value] #: Array[Prism::Node?]
        when Prism::MultiWriteNode, Prism::MatchRequiredNode, Prism::MatchPredicateNode
          names_in = targets(node)
          values = [node.value]
        when Prism::CaseMatchNode
          names_in = node.conditions.flat_map { targets(_1.pattern) }
          values = [node.predicate]
        when Prism::ForNode
          names_in = targets(node.index)
          values = [node.collection]
        when Prism::CallNode, Prism::SuperNode
          block = node.block
          next unless block.is_a?(Prism::BlockNode)

          names_in = given_to(block)
          values = [node.is_a?(Prism::CallNode) ? node.receiver : nil, node.arguments]
        else next
        end
        next if names_in.empty?

        read = Set.new #: Set[Symbol]
        inner = values.compact #: Array[Prism::Node]
        while (child = inner.pop)
          next if SCOPES.any? { child.is_a?(_1) }

          read << child.name if child.is_a?(Prism::LocalVariableReadNode)
          read << :it if child.is_a?(Prism::ItLocalVariableReadNode)
          inner.concat(child.compact_child_nodes)
        end
        names_in.each { writes << [_1, read] }
      end
      found = names.to_set
      size = -1
      until size == found.size
        size = found.size
        writes.each { |name, read| found << name if read.intersect?(found) }
      end
      found.to_a
    end

    # The locals that a node writes as targets.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def self.targets(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableTargetNode) }
    end

    # The names that a block has for what the call hands it.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Array[Symbol]
    def self.given_to(block)
      parameters = block.parameters
      case parameters
      when Prism::ItParametersNode then [:it]
      when Prism::NumberedParametersNode then (1..parameters.maximum).map { :"_#{_1}" }
      when Prism::BlockParametersNode
        locals = Locals.new
        locals.take(parameters, 0)
        locals.parameters.map(&:name)
      else []
      end
    end

    # The local named of the def, with its first write where the shape lets
    # the checker's types of its writes settle what it holds: the first
    # write in the text one the checker follows, and no target among them.
    # A later write the checker follows lands in same, and must hold the
    # first write's type exactly: the checker carries the type of the last
    # followed write into the code it does not follow, so a member there,
    # as `x = nil` after `x = name_or_nil`, would be the narrower type a
    # write in a block escapes.
    # @rbs node: Prism::DefNode
    # @rbs name: Symbol
    # @rbs writes: Array[Write]
    # @rbs lines: Set[Integer]
    # @rbs tested: Set[Symbol]
    # @rbs given: bool -- whether it is a parameter, whose first value no write in the def gives
    # @rbs outrun: bool -- whether a write follows a block that reads it
    # @rbs short: bool -- whether a rescue is all that hides a write of it
    #: (Prism::DefNode, Symbol, Array[Write], Set[Integer], Set[Symbol], ?given: bool, ?outrun: bool, ?short: bool) -> Check
    def self.check(node, name, writes, lines, tested, given: false, outrun: false, short: false)
      head, *rest = writes
      first = head if head && !given && !head.again && !head.target && rest.none?(&:target) && !tested.include?(name) && !tested.include?(ANY)
      place = ->(write) { Place.new(line: write.line, column: write.column) } #: ^(Write) -> Place
      kept = writes.flat_map do |write|
        keeps = write.keeps or next []
        earlier = writes.select { _1.offset < write.offset }.map(&place) #: Array[Place?]
        earlier << nil if given
        earlier.map { [_1, place.(write), keeps] }
      end #: Array[[Place?, Place, Symbol]]
      Check.new(line: node.location.start_line, last: node.location.end_line, name: name.to_s,
                first: first && place.(first), again: rest.select(&:again).map(&place), same: rest.reject(&:again).map(&place), lines: lines,
                late: short || outrun || writes.any?(&:again), cuts: writes.flat_map { |write| write.cuts.map { [place.(write), _1] } }, kept: kept, short: short)
    end

    # A call that can write any local of the def where the walk sees no
    # write, as `binding.local_variable_set(:x, 1)` or `eval("x = 1")` does.
    OPENERS = %i[binding eval].freeze #: Array[Symbol]

    # The name tested holds when the body calls one of OPENERS: every local
    # of the def may be written where the walk sees no write.
    ANY = :"*" #: Symbol

    # The locals a condition of the body reads. The checker narrows a local
    # it tests, as `if x.is_a?(Integer)` or `if x`, and keeps the narrowed
    # type past a write it does not follow: with `x = flag ? 1 : "s"`, then
    # `if x.is_a?(Integer)`, then `x = "t"` in a block, it reads Integer
    # where the local holds a String, though the write is at a member of
    # the first write's type. A local read anywhere in a condition is left
    # out, whatever the test, which may leave out a test that narrows
    # nothing; names are not told apart by depth, so a block's own local of
    # the same name leaves it out too.
    # @rbs body: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def self.tested(body)
      names = Set.new #: Set[Symbol]
      conditions = [] #: Array[Prism::Node]
      queue = [body] #: Array[Prism::Node]
      while (node = queue.pop)
        next if SCOPES.any? { node.is_a?(_1) }

        case node
        when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode then conditions << node.predicate
        when Prism::CaseNode, Prism::CaseMatchNode then (predicate = node.predicate) && conditions << predicate
        when Prism::WhenNode then conditions.concat(node.conditions)
        when Prism::AndNode, Prism::OrNode then conditions << node.left << node.right
        when Prism::MatchPredicateNode, Prism::MatchRequiredNode then conditions << node.value
        when Prism::CallNode
          receiver = node.receiver
          conditions << receiver if receiver && (node.safe_navigation? || node.name == :!)
          names << ANY if receiver.nil? && OPENERS.include?(node.name)
        end
        queue.concat(node.compact_child_nodes)
      end
      while (node = conditions.pop)
        next if SCOPES.any? { node.is_a?(_1) }

        names << node.name if node.is_a?(Prism::LocalVariableReadNode)
        conditions.concat(node.compact_child_nodes)
      end
      names
    end

    # The checks that stand: those whose every write the checker typed,
    # each later one at the type of the first write or at one of its
    # members, in a def the checker reports nothing in. Then a later write
    # holds no value the first write's type leaves out, so the type the
    # checker keeps is the local's. A write the checker took as untyped
    # holds what it may, which is how the hole opens. Where a rescue may cut a
    # body short, each write must hold the type of the body's last one, or a
    # member of it, whatever else the checker follows.
    # @rbs checks: Array[Check]
    # @rbs writes: Hash[[Integer, Integer], LocalWrite]
    # @rbs reported: Set[Integer]
    #: (Array[Check], Hash[[Integer, Integer], LocalWrite], Set[Integer]) -> Array[Check]
    def self.followed(checks, writes, reported)
      checks.select do |check|
        typed = ->(place) { (write = writes[[place.line, place.column]]) && write.name == check.name && write.type != "untyped" ? write : nil } #: ^(Place) -> LocalWrite?
        next false unless check.cuts.all? { |early, last| (one = typed.(early)) && (other = typed.(last)) && (one.type == other.type || members(other.type).include?(one.type)) }
        next false unless check.kept.all? { |early, last, keeps| early && (one = typed.(early)) && (other = typed.(last)) && single?(other.type) && left(one.type, keeps).all? { |type| members(other.type).include?(type) } }
        next true if check.short

        first = check.first && writes[[check.first.line, check.first.column]]
        next false unless first && first.name == check.name && first.type != "untyped"
        next false if reported.any? { _1.between?(check.line, check.last) }

        members = members(first.type)
        check.same.all? { (write = typed.(_1)) && write.type == first.type } &&
          check.again.all? { (write = typed.(_1)) && (write.type == first.type || members.include?(write.type)) }
      end
    end

    # Whether the type says nothing of what its values hold. A list that a `||=`
    # gives a local may be changed later, and the guards of changed lists read
    # the plain writes of a local alone, so its type is not kept.
    # @rbs type: String
    #: (String) -> bool
    def self.single?(type) = members(type).all? { _1.match?(SINGLE) }

    # The members of a type that a `||=` or a `&&=` may leave in a local.
    # @rbs type: String
    # @rbs keeps: Symbol
    #: (String, Symbol) -> Array[String]
    def self.left(type, keeps)
      return members(type) - %w[nil false] if keeps == :truthy

      members(type).select { %w[nil false bool].include?(_1) }
    end

    # All that a local can hold, as the union of the types of its writes, nil
    # where the checker typed one not at all or in part, where the shape does
    # not list each write (check), or where a type is not a class, nil, or
    # bool: another name may change the members of a list. The union has no
    # parentheses around it, which the checker's annotations refuse.
    # @rbs check: Check
    # @rbs writes: Hash[[Integer, Integer], LocalWrite]
    #: (Check, Hash[[Integer, Integer], LocalWrite]) -> String?
    def self.held(check, writes)
      first = check.first or return nil
      arms = [first, *check.same, *check.again].flat_map do |place|
        write = writes[[place.line, place.column]]
        return nil unless write && write.name == check.name && !write.loose

        members(write.type)
      end
      arms.uniq!
      return nil unless arms.all? { _1.match?(PLAIN_ARM) }

      arms.sort.join(" | ")
    end

    # A type with no parameter: a class, nil, or bool.
    PLAIN_ARM = /\A(?:::[A-Z]\w*(?:::[A-Z]\w*)*|nil|bool)\z/ #: Regexp

    # The members of a union as the checker prints it, split at the top
    # level only, inside the parentheses Steep puts around a union.
    # @rbs type: String
    #: (String) -> Array[String]
    def self.members(type)
      inner = type[/\A\((.*)\)\z/m, 1]
      return members(inner) if inner && members_closed?(inner)

      parts = [] #: Array[String]
      depth = 0
      current = +""
      type.each_char do |char|
        depth += 1 if "([{".include?(char)
        depth -= 1 if ")]}".include?(char)
        if depth.zero? && char == "|"
          parts << current.strip
          current = +""
        else
          current << char
        end
      end
      parts << current.strip
      parts
    end

    # Whether every bracket the text opens it closes, in order, so that
    # parentheses around it wrap the whole of it.
    # @rbs text: String
    #: (String) -> bool
    def self.members_closed?(text)
      depth = 0
      text.each_char do |char|
        depth += 1 if "([{".include?(char)
        depth -= 1 if ")]}".include?(char)
        return false if depth.negative?
      end
      depth.zero?
    end

    # The writes of a body that stand in a branch with a call or a way out
    # after them, by where they start. The call may be a `raise` or a method
    # that never returns, and the checker then leaves the whole branch out of
    # what the locals hold in the rescue:
    #
    #   if late
    #     note = "late"
    #     raise Late
    #   end
    # @rbs body: Prism::Node
    #: (Prism::Node) -> Set[Integer]
    def self.dropped(body)
      found = Set.new #: Set[Integer]
      branches = [] #: Array[Prism::Node]
      queue = [body] #: Array[Prism::Node]
      while (node = queue.pop)
        next if SCOPES.any? { node.is_a?(_1) }

        branches << node if BRANCHES.any? { node.is_a?(_1) }
        queue.concat(node.compact_child_nodes)
      end
      branches.each do |branch|
        writes = [] #: Array[Prism::Node]
        leaves = [] #: Array[Integer]
        branch.breadth_first_search do |node|
          writes << node if WRITES.any? { node.is_a?(_1) }
          leaves << node.location.end_offset if LEAVES.any? { node.is_a?(_1) }
          false
        end
        writes.each { |write| found << write.location.start_offset if leaves.any? { _1 > write.location.end_offset } }
      end
      found
    end

    # Whether the def holds a retry, which runs the body of its begin again.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.retried?(node)
      queue = [node.body] #: Array[Prism::Node?]
      while (each = queue.pop)
        return true if each.is_a?(Prism::RetryNode)

        queue.concat(each.compact_child_nodes) unless SCOPES.any? { each.is_a?(_1) }
      end
      false
    end

    # Records the locals of the def and of its blocks under node. frames
    # holds the frames around node, the def's first, as Prism counts a
    # local's depth from the last. around holds the first lines of the calls
    # and the writes of instance variables around node in the def.
    # @rbs node: Prism::Node
    # @rbs frames: Array[Frame]
    # @rbs retried: bool
    # @rbs locals: Locals
    # @rbs around: Array[Integer]
    #: (Prism::Node, Array[Frame], bool, Locals, Array[Integer]) -> void
    def self.walk(node, frames, retried, locals, around)
      if SCOPES.any? { node.is_a?(_1) }
        # `def (x = one).name` and `class << (x = one)` run the write in the
        # def around them, where the checkers read none.
        written = node.receiver if node.is_a?(Prism::DefNode)
        written = node.expression if node.is_a?(Prism::SingletonClassNode)
        walk(written, later(frames), retried, locals, around) if written
        return
      end

      # A default writes a local where the caller gives no value, and the
      # checker takes the write as sure.
      if frames.size > 1 && (node.is_a?(Prism::OptionalParameterNode) || node.is_a?(Prism::OptionalKeywordParameterNode))
        locals.closure_default = true if node.value.breadth_first_search { |part| WRITES.any? { part.is_a?(_1) } }

      end

      around = [*around, *carried(node)]
      # A splat in `when` is a form the type checkers do not read, so the
      # writes are matched with `any?` as the carriers are.
      if node.is_a?(Prism::LocalVariableReadNode)
        frame = holder(frames, node.depth)
        if frame
          local = Local.new(name: node.name, frame: frame.id)
          locals.reads[local] << around
          inner = frames.fetch(-node.depth).last if node.depth.positive?
          locals.captured[local] = [inner, locals.captured.fetch(local, inner)].min if inner
        end
      elsif node.is_a?(Prism::ItLocalVariableReadNode)
        locals.reads[Local.new(name: :it, frame: frames.fetch(-1).id)] << around
      elsif WRITES.any? { node.is_a?(_1) }
        write = node #: Prism::LocalVariableWriteNode
        if (frame = holder(frames, write.depth))
          start = write.location
          local = Local.new(name: write.name, frame: frame.id)
          locals.writes[local] << Write.new(again: frame.again, line: start.start_line, column: start.start_character_column, offset: start.start_offset,
                                            target: node.is_a?(Prism::LocalVariableTargetNode), cuts: [], keeps: KEEPS.find { |type, _| node.is_a?(type) }&.last)
          locals.reads[local] << around if READ_WRITES.any? { node.is_a?(_1) }
        end
      end
      spread(node, frames, locals) if node.is_a?(Prism::MultiWriteNode)
      inside = ->(part, within) { walk(part, within, retried, locals, around) } #: ^(Prism::Node, Array[Frame]) -> void
      case node
      when Prism::BlockNode, Prism::LambdaNode
        opened = Frame.new(id: locals.frames += 1, again: false, last: node.location.end_offset)
        locals.take(node.parameters, opened.id)
        locals.default(node.parameters, opened.id) if node.is_a?(Prism::BlockNode)
        node.compact_child_nodes.each { inside.(_1, [*later(frames), opened]) }
      when Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::RescueNode, Prism::EnsureNode
        node.compact_child_nodes.each { inside.(_1, later(frames)) }
      when Prism::RescueModifierNode
        inside.(node.expression, frames)
        locals.cut(node.expression)
        inside.(node.rescue_expression, later(frames))
      when Prism::BeginNode
        within = !node.ensure_clause.nil? || (retried && !node.rescue_clause.nil?) ? later(frames) : frames
        node.compact_child_nodes.each { inside.(_1, within) }
        locals.cut(node.statements) if node.rescue_clause
      # The checker keeps a local's type past a pattern or a named capture
      # that writes it.
      when Prism::MatchRequiredNode, Prism::MatchPredicateNode
        inside.(node.value, frames)
        inside.(node.pattern, later(frames))
      when Prism::MatchWriteNode
        inside.(node.call, frames)
        node.targets.each { inside.(_1, later(frames)) }
      # The checkers read no write in a condition of `when`.
      when Prism::WhenNode
        node.conditions.each { inside.(_1, later(frames)) }
        (body = node.statements) && inside.(body, frames)
      else
        within = FOLLOWED.any? { node.is_a?(_1) } ? frames : later(frames)
        node.compact_child_nodes.each { inside.(_1, within) }
      end
    end

    # The lines where the checker reports a type of what the node carries on.
    # A multiple assignment carries its value to a line of each target.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Integer]
    def self.carried(node)
      return CARRIERS.any? { node.is_a?(_1) } ? [node.location.start_line] : [] unless node.is_a?(Prism::MultiWriteNode)

      targets = [*node.lefts, node.rest, *node.rights].compact #: Array[Prism::Node]
      targets.each { |target| targets.concat(target.compact_child_nodes) }
      targets.map { _1.location.start_line }.uniq
    end

    # The frame that holds a local of that depth, or nil where it lies
    # outside what the walk began with.
    # @rbs frames: Array[Frame]
    # @rbs depth: Integer
    #: (Array[Frame], Integer) -> Frame?
    def self.holder(frames, depth) = depth < frames.size ? frames[-1 - depth] : nil

    # The frames around code that the checker does not follow.
    # @rbs frames: Array[Frame]
    #: (Array[Frame]) -> Array[Frame]
    def self.later(frames) = frames.map { _1.with(again: true) }

    # Records the locals that a multiple assignment writes from
    # a value that is no array literal with no splat (Locals#spread). An
    # array literal, as `a, b = b, a`, is a tuple the checker spreads one
    # element a target.
    # @rbs node: Prism::MultiWriteNode
    # @rbs frames: Array[Frame]
    # @rbs locals: Locals
    #: (Prism::MultiWriteNode, Array[Frame], Locals) -> void
    def self.spread(node, frames, locals)
      value = node.value
      return if value.is_a?(Prism::ArrayNode) && value.elements.none? { _1.is_a?(Prism::SplatNode) }

      targets = [*node.lefts, node.rest, *node.rights].compact #: Array[Prism::Node]
      while (target = targets.pop)
        case target
        when Prism::LocalVariableTargetNode
          frame = holder(frames, target.depth)
          locals.spread << Local.new(name: target.name, frame: frame.id) if frame
        when Prism::SplatNode then (expression = target.expression) && targets << expression
        when Prism::MultiTargetNode then targets.concat([*target.lefts, target.rest, *target.rights].compact)
        end
      end
    end
  end
end
