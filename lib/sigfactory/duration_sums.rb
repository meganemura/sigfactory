# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "duration_values"
require_relative "facts"
require_relative "next_values"
require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text and the calls the checker found in it in, the defs
  # where a method of Ruby's own may be handed a length of time out, with the
  # lines of the calls and instance variable writes in each. It also says
  # which refusals of the checker stand only on such a call.
  #
  # Active Support lets a number, a Time, and a Date take an
  # ActiveSupport::Duration, and the signatures of Ruby know nothing of it.
  # `60 * 5.minutes` is a Duration, where they say Integer, and
  # `Date.today + 1.hour` is a time with a zone, where they say Date. So the
  # checker refuses code that runs, and goes on with the type that the
  # signature gives: Results leaves such a def untyped, and Workspace a value
  # written or passed on one of those lines.
  #
  # It asks what the argument is and never which method would give another
  # class, but for the few in PLAIN, so a method of Ruby that nobody thought
  # of is held too. It knows Prism and nothing of Steep or files.
  module DurationSums
    DURATION = "::ActiveSupport::Duration" #: String

    # The methods whose result says nothing of the class of what they are
    # handed.
    PLAIN = %w[== != < <= > >= === eql? equal? include? member? cover? sleep].to_set.freeze #: Set[String]

    # Those that a Date answers with a Date in the signatures, whatever they
    # are handed: an argument with no type may be a Duration.
    DATED = { "::Date#+" => nil, "::DateTime#+" => nil, "::Range#step" => /::Date/, "::Range#%" => /::Date/ }.freeze #: Hash[String, Regexp?]

    # The writes that add: the checker gives no call for one.
    ADDS = [Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::GlobalVariableOperatorWriteNode,
            Prism::ConstantOperatorWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::CallOperatorWriteNode, Prism::IndexOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The values that are no Duration by their looks.
    LITERALS = [Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::ArrayNode].freeze #: Array[singleton(Prism::Node)]

    # What the calls that give a Duration reach.
    LENGTHS = /\A::(?:(?:Numeric|Integer)#(?:second|minute|hour|day|week|fortnight|month|year)s?|ActiveSupport::Duration#[-+*%])\z/ #: Regexp

    # What Active Support makes take a Duration: a number hands a sum to the
    # Duration's coerce, whose Scalar has these five and what orders it, and
    # no other.
    ORDERS = %w[< <= > >=].freeze #: Array[String]
    SUMS = [*%w[+ - * / %], *ORDERS].freeze #: Array[String]
    SIGNS = { "Integer" => SUMS, "Float" => SUMS, "Rational" => SUMS, "BigDecimal" => SUMS,
              "Time" => %w[+ -], "Date" => %w[+ -], "DateTime" => %w[+ -] }.freeze #: Hash[String, Array[String]]
    # The times that Active Support lets a Time be ordered beside, and
    # subtract. A Date is none: Ruby refuses the first and raises for it.
    TIMES = %w[Time DateTime ActiveSupport::TimeWithZone].to_set.freeze #: Set[String]
    NUMBERS = %w[Integer Float Rational BigDecimal].to_set.freeze #: Set[String]

    PASSED = /\ACannot pass a value of type `(.+)` as an argument of type `(?:::Numeric|\(::Numeric & ::_ToR\)|\(::real \| ::BigDecimal\))`/ #: Regexp
    # A method of Ruby's own that asks for a whole number gets one from a
    # Duration, which hands to_int on to its value: `[1, 2].first(1.second)`.
    # One that takes a Float alone, as Math.sqrt, raises. The signature of
    # Timeout.timeout names its number by a letter, and its body only adds
    # to it.
    ASKED = /\ACannot pass a value of type `(.+)` as an argument of type `(.+)`/ #: Regexp
    WHOLE = %w[Integer Numeric int].to_set.freeze #: Set[String]
    COUNTED = (WHOLE | %w[Float Rational nil]).freeze #: Set[String]
    LETTER = /\A[A-Z]\w*\(\d+\)\z/ #: Regexp

    # The operators that change neither side.
    KEEPS_NONE = %i[+ - * / % == != < <= > >= <=>].to_set.freeze #: Set[Symbol]
    # The writers of a record of Active Record. No list or hash has one, and
    # what a record gives back has the type of its column.
    RECORD_WRITERS = %i[update! update_attribute update_column update_columns assign_attributes].to_set.freeze #: Set[Symbol]
    # The methods by which a collection of Ruby's own keeps what it is given,
    # beside the ones whose names end in `!` or `=`.
    STORES = %i[<< push append unshift prepend insert concat add add? store fill replace merge update default_proc= enq].to_set.freeze #: Set[Symbol]
    # The calls that only look for a name or a key, so that the receiver gets
    # nothing of what it gives back under it.
    LOOKUPS = %i[[] fetch dig].to_set.freeze #: Set[Symbol]
    READS_LOCAL = /\APrism::(?:It)?LocalVariableReadNode\z/ #: Regexp

    # The nodes that give a local a value.
    LOCAL = /\APrism::LocalVariable\w*(?:Write|Target)Node\z/ #: Regexp

    # The calls that write by a name that the text gives.
    SENDS = %i[public_send send __send__ try try!].to_set.freeze #: Set[Symbol]

    # A text that makes a length of time.
    UNITS = /(?:\.|&:)(?:second|minute|hour|day|week|fortnight|month|year)s?\b|\bDuration\b/ #: Regexp

    # The types that may be a length of time with no word of it.
    LOOSE = /\b(?:untyped|top)\b|(?<!\w)::(?:Basic)?Object\b/ #: Regexp

    WRITER = /\A([a-z_]\w*)=\z/ #: Regexp

    # The column types that cast every value they are given: a length of time
    # assigned to one is a String or a number when it is read. A date keeps
    # the length, and so may the type of an enum.
    CASTS = /\A(?:ActiveModel::Type::(?:String|ImmutableString|Integer|BigInteger|Float|Decimal|Boolean)|ActiveRecord::Type::Text|ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer)\z/ #: Regexp
    CAST = %w[::String ::Integer ::Float ::BigDecimal bool nil].to_set.freeze #: Set[String]

    NO_OVERLOAD = /\ACannot find compatible overloading of method `([^`]+)` of type `(.+)`/ #: Regexp

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call] -- the calls of the text
    # @rbs dated: Set[Integer] -- the lines where a variable is given a Date
    # @rbs timed: bool -- whether Active Support may be loaded
    # @rbs library: ^(String) -> bool -- whether a signature of Ruby's or of a library declares the class, by its name
    # @rbs given: Set[String] -- the readers that may give a Duration (given)
    # @rbs columns: Set[String] -- the readers of the models' columns that never do, as a call says what it reached (columns)
    #: (String, Array[Parameters::Call], Set[Integer], timed: bool, library: ^(String) -> bool, ?given: Set[String], ?columns: Set[String]) -> NextValues::Found
    def self.scan(text, calls, dated, timed:, library:, given: Set.new, columns: Set.new)
      found = calls.filter_map do |call|
        next if kept?(call)

        why = why(call, timed, library) and [call.line, why]
      end.to_h #: Hash[Integer, String]
      # `day += 1.hour`, and with a reader or an index, whose class no row
      # says: a Date anywhere in the text counts there.
      adds = timed && text.include?("+=") && (dated.any? || calls.any? { |call| [call.receiver_type, *call.arguments.map(&:last)].any? { _1.to_s.include?("::Date") } })
      reads = given.any? { text.include?(_1) }
      return NextValues::NONE if found.empty? && !adds && !reads

      result = Trees.parse(text)
      return NextValues::NONE unless result.success?

      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      queue = [[result.value, result.value]] #: Array[[Prism::Node, Prism::Node]]
      queue.each do |node, scope|
        node.compact_child_nodes.each { |child| queue << [child, NextValues::SCOPES.any? { child.is_a?(_1) } ? child : scope] }
        # A call stands at the line of its name, and one with none at its own.
        line = [node.is_a?(Prism::CallNode) ? node.message_loc&.start_line : nil, node.location.start_line].compact.find { found.key?(_1) }
        why = found[line] if line
        line, why = node.location.start_line, "it adds a value to a Date, which gives a time where the value is an ActiveSupport::Duration," if why.nil? && adds && adds?(node, dated)
        reader = reads && why.nil? ? reader(node, scope) : nil
        reader = nil if reader && given.include?(reader) && node.is_a?(Prism::CallNode) && column?(node, calls, columns)
        line, why = node.location.start_line, "it reads `#{reader}`, which is given an ActiveSupport::Duration that Ruby's signatures do not know of," if reader && given.include?(reader)
        next unless line && why
        lines << line
        unless scope.is_a?(Prism::DefNode)
          carried(scope, node, lines)
          next
        end
        next if defs.key?(scope.location.start_line)

        defs[scope.location.start_line] = "#{why} on line #{line}"
        NextValues.carriers(scope, scope, lines)
      end
      NextValues::Found.new(defs: defs, lines: lines)
    end

    # The readers that Rails makes for the columns whose type casts all that
    # it is given (CASTS), and that nothing of the app may answer instead,
    # each on the model and on the interfaces that its signature holds.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def self.columns(facts)
      own = facts.namespaces.flat_map { |one| one.defined_methods.reject(&:singleton).map(&:name) }.to_set #: Set[String]
      facts.models.flat_map do |model|
        (model.attributes + model.virtual_attributes).select { |one| one.type.match?(CASTS) && Results.arms(one.reads.to_s).all? { CAST.include?(_1) } }.map(&:name).reject { own.include?(_1) || model.replaced.key?(_1) }
             .flat_map { |name| ["", "::_Record", "::_Unsaved"].map { "::#{model.name}#{_1}##{name}" } }
      end.to_set
    end

    # Whether each call of the name on the line of the node reached the reader
    # of such a column. A call with no row has no type either.
    # @rbs node: Prism::CallNode
    # @rbs calls: Array[Parameters::Call]
    # @rbs columns: Set[String]
    #: (Prism::CallNode, Array[Parameters::Call], Set[String]) -> bool
    def self.column?(node, calls, columns)
      return false if columns.empty?

      line = (node.message_loc || node.location).start_line
      rows = calls.select { _1.line == line && _1.name == node.name.to_s }
      rows.any? && rows.all? { |row| row.reached.any? && row.reached.all? { columns.include?(_1) } }
    end
    private_class_method :column?

    # Adds the lines of a class body or of a file that may carry the value of
    # the node. A statement there with no local of its own, as many tests are,
    # hands a value on only through what stands around the node: the calls it
    # is given to, and the write that keeps the last of them. One whose locals
    # all end with a block in it is held whole, and any other body is.
    # @rbs scope: Prism::Node
    # @rbs node: Prism::Node
    # @rbs lines: Set[Integer]
    #: (Prism::Node, Prism::Node, Set[Integer]) -> void
    def self.carried(scope, node, lines)
      around = [node] #: Array[Prism::Node]
      parents = {} #: Hash[Prism::Node, Prism::Node]
      parents.compare_by_identity
      inside = [scope] #: Array[Prism::Node]
      inside.each do |each|
        each.compact_child_nodes.each do |child|
          next if NextValues::SCOPES.any? { child.is_a?(_1) }

          parents[child] = each
          inside << child
        end
      end
      while (parent = parents[around.last])
        around << parent
      end
      at = around.rindex { _1.is_a?(Prism::StatementsNode) }
      statement = around[at - 1] if at&.positive?
      # A name written as a key, `params["length"]`, is not the value yet.
      around.shift(2) if looked_up?(node, around[1], around[2])
      node = around.first || node
      return NextValues.carriers(scope, scope, lines) if statement.nil? || around.drop(1).zip(around).any? { |outer, inner| inner && kept_by?(outer, inner) }

      if locals?(statement)
        # A local of a block in the statement, as most tests write, ends with it.
        apart = !outer_local?(statement) && !kept_in?(statement, node)
        return NextValues.carriers(apart ? statement : scope, scope, lines)
      end

      queue = [statement] #: Array[Prism::Node]
      queue.each do |each|
        lines << each.location.start_line if NextValues::CARRIERS.any? { each.is_a?(_1) }
        on_way = around.any? { _1.equal?(each) }
        each.compact_child_nodes.each do |child|
          next if NextValues::SCOPES.any? { child.is_a?(_1) }
          next if on_way && (each.is_a?(Prism::StatementsNode) || each.is_a?(Prism::BlockNode) || child.is_a?(Prism::BlockNode)) && around.none? { _1.equal?(child) }

          queue << child
        end
      end
    end
    private_class_method :carried

    # Whether the node is the name that a lookup asks for (LOOKUPS).
    # @rbs node: Prism::Node
    # @rbs arguments: Prism::Node?
    # @rbs call: Prism::Node?
    #: (Prism::Node, Prism::Node?, Prism::Node?) -> bool
    def self.looked_up?(node, arguments, call)
      (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)) && arguments.is_a?(Prism::ArgumentsNode) &&
        call.is_a?(Prism::CallNode) && LOOKUPS.include?(call.name) && call.block.nil?
    end
    private_class_method :looked_up?

    # Whether the call hands what stands in it to an object that stays after
    # the statement: `@days << Date.today + 1.hour`, where a later statement
    # reads the list. Such an object is a variable of the class's, a constant
    # that holds no class, or what a reader gives. A method of the project's
    # own needs no such care, since its parameter gets no type from the line.
    # @rbs call: Prism::Node
    # @rbs part: Prism::Node -- the part of the call that holds the value
    #: (Prism::Node, Prism::Node) -> bool
    def self.kept_by?(call, part)
      return false unless call.respond_to?(:receiver)

      node = call #: untyped
      receiver = node.receiver
      return false if receiver.nil? || receiver.equal?(part) || (node.respond_to?(:name) && (KEEPS_NONE.include?(node.name) || RECORD_WRITERS.include?(node.name)))

      nodes = [root(receiver)] #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::CallNode)
        case each
        when Prism::CallNode then each.receiver.nil? && each.arguments.nil? && each.block.nil?
        when Prism::ConstantReadNode, Prism::ConstantPathNode then !each.name.to_s.match?(/[a-z]/)
        else each.class.name.to_s.match?(/\APrism::(?:Instance|Class|Global)Variable/)
        end
      end
    end
    private_class_method :kept_by?

    # Whether a call in the statement may hand the value, or a local that may
    # hold it, to an object that stays (kept_by?), or to what a local holds.
    # It may do so by an argument, by what its block gives, by a method handed
    # on as a block, and as a target of a multiple write.
    # @rbs statement: Prism::Node
    # @rbs value: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def self.kept_in?(statement, value)
      held = holding(statement, value)
      nodes = [statement] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes.reject { |child| NextValues::SCOPES.any? { child.is_a?(_1) } })
        if node.is_a?(Prism::MultiWriteNode)
          nodes_in(node).any? { |one| one.is_a?(Prism::CallTargetNode) || one.is_a?(Prism::IndexTargetNode) } && carries?(node.value, value, held)
        elsif node.is_a?(Prism::CallNode)
          handed_by_call?(node, value, held)
        elsif node.respond_to?(:receiver) && node.respond_to?(:value)
          call = node #: untyped
          carries?(call.value, value, held) && (kept_by?(node, call.value) || on_local?(call))
        end
      end
    end
    private_class_method :kept_in?

    # Whether a call hands the value to an object that stays.
    # @rbs call: Prism::CallNode
    # @rbs value: Prism::Node
    # @rbs held: Set[Symbol]
    #: (Prism::CallNode, Prism::Node, Set[Symbol]) -> bool
    def self.handed_by_call?(call, value, held)
      receiver = call.receiver
      block = call.block
      arguments = call.arguments&.arguments || [] #: Array[Prism::Node]
      given = arguments.select { |one| carries?(one, value, held) }
      # A method of something else may take what the call goes through.
      if block.is_a?(Prism::BlockArgumentNode) && !block.expression.is_a?(Prism::SymbolNode)
        return true if [receiver, *arguments].compact.any? { carries?(_1, value, held) }
      end
      last = block.body if block.is_a?(Prism::BlockNode)
      last = last.body.last if last.is_a?(Prism::StatementsNode)
      given << last if last && stores?(call.name) && carries?(last, value, held)
      return false if given.empty?
      return true if kept_by?(call, given.fetch(0)) || on_local?(call)
      return false if receiver.nil? || RECORD_WRITERS.include?(call.name)

      # What another object gives may stay as well: `Cart.days << day`.
      return true if nodes_in(receiver).any? { |one| one.is_a?(Prism::CallNode) && ClosedWorld::METHOD_OBJECTS.include?(one.name) }

      if ClosedWorld::SENDS.include?(call.name)
        name = arguments.first
        return !name.is_a?(Prism::SymbolNode) || stores?(name.unescaped.to_sym)
      end
      stores?(call.name) && !fresh?(receiver)
    end
    private_class_method :handed_by_call?

    # Whether a list, a hash, or a set may keep what a call of the name gets.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def self.stores?(name) = STORES.include?(name) || (name.end_with?("!") && name != :!) || (name.end_with?("=") && !KEEPS_NONE.include?(name))
    private_class_method :stores?

    # Whether the value of a node is made there.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.fresh?(node) = [Prism::ArrayNode, Prism::HashNode, Prism::StringNode, Prism::InterpolatedStringNode].any? { node.is_a?(_1) }
    private_class_method :fresh?

    # A node and every node below it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.nodes_in(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
    end
    private_class_method :nodes_in

    # The names of the locals that may hold the value, or what holds it: the
    # ones written from it, and the parameters of a block that a call on it or
    # with it runs. They are followed until no name is new.
    # @rbs statement: Prism::Node
    # @rbs value: Prism::Node
    #: (Prism::Node, Prism::Node) -> Set[Symbol]
    def self.holding(statement, value)
      held = Set.new #: Set[Symbol]
      nodes = [statement] #: Array[Prism::Node]
      nodes.each { |node| nodes.concat(node.compact_child_nodes.reject { |child| NextValues::SCOPES.any? { child.is_a?(_1) } }) }
      loop do
        before = held.size
        nodes.each do |node|
          call = node #: untyped
          case node
          when Prism::MultiWriteNode then held.merge(taken_apart(node)) if carries?(node.value, value, held)
          when Prism::CaseMatchNode, Prism::MatchRequiredNode, Prism::MatchPredicateNode, Prism::MatchWriteNode, Prism::ForNode
            held.merge(taken_apart(node)) if carries?(node, value, held)
          when Prism::CallNode, Prism::SuperNode
            block = node.block
            next unless block.is_a?(Prism::BlockNode)

            given = [(node.receiver if node.is_a?(Prism::CallNode)), node.arguments].compact #: Array[Prism::Node]
            held.merge(block.locals | UNNAMED) if given.any? { carries?(_1, value, held) }
          else
            held << call.name if node.class.name.to_s.match?(/\APrism::LocalVariable\w*WriteNode\z/) && carries?(call.value, value, held)
          end
        end
        return held if held.size == before
      end
    end
    private_class_method :holding

    # The parameters of a block that gives them no name.
    UNNAMED = [:it, *(1..9).map { :"_#{_1}" }].freeze #: Array[Symbol]

    # The locals that stand in the node for what it takes apart.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def self.taken_apart(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableTargetNode) }
    end
    private_class_method :taken_apart

    # Whether the part of a statement is the value, or reads a local that may
    # hold it.
    # @rbs part: Prism::Node
    # @rbs value: Prism::Node
    # @rbs held: Set[Symbol]
    #: (Prism::Node, Prism::Node, Set[Symbol]) -> bool
    def self.carries?(part, value, held)
      nodes = [part] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        node.equal?(value) || (node.is_a?(Prism::LocalVariableReadNode) && held.include?(node.name)) || (node.is_a?(Prism::ItLocalVariableReadNode) && held.include?(:it))
      end
    end
    private_class_method :carries?

    # Whether the call may change what a local holds.
    # @rbs call: untyped
    #: (untyped) -> bool
    def self.on_local?(call)
      return false if call.receiver.nil? || (call.respond_to?(:name) && (KEEPS_NONE.include?(call.name) || RECORD_WRITERS.include?(call.name)))

      root(call.receiver).class.name.to_s.match?(READS_LOCAL)
    end
    private_class_method :on_local?

    # What a chain of calls starts from: `@days` of `@days.first.hours`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node
    def self.root(node) = node.is_a?(Prism::CallNode) && (on = node.receiver) ? root(on) : node
    private_class_method :root

    # Whether the statement writes a local, or holds a block that takes a
    # value.
    # @rbs statement: Prism::Node
    #: (Prism::Node) -> bool
    def self.locals?(statement)
      nodes = [statement] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes.reject { |child| NextValues::SCOPES.any? { child.is_a?(_1) } })
        node.class.name.to_s.match?(LOCAL) || ((node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && !node.parameters.nil?)
      end
    end
    private_class_method :locals?

    # Whether the statement uses a local that the body around it holds.
    # @rbs statement: Prism::Node
    #: (Prism::Node) -> bool
    def self.outer_local?(statement)
      nodes = [[statement, 0]] #: Array[[Prism::Node, Integer]]
      nodes.any? do |node, blocks|
        within = blocks + (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) ? 1 : 0)
        nodes.concat(node.compact_child_nodes.reject { |child| NextValues::SCOPES.any? { child.is_a?(_1) } }.map { [_1, within] })
        local = node #: untyped
        node.class.name.to_s.match?(/\APrism::LocalVariable/) && local.depth >= blocks
      end
    end
    private_class_method :outer_local?

    # Whether the node adds to a variable or a reader that may hold a Date
    # what may be a Duration.
    # @rbs node: Prism::Node
    # @rbs dated: Set[Integer]
    #: (Prism::Node, Set[Integer]) -> bool
    def self.adds?(node, dated)
      return false unless ADDS.any? { node.is_a?(_1) }

      write = node #: untyped
      return false unless write.binary_operator == :+ && LITERALS.none? { write.value.is_a?(_1) }

      !(node.is_a?(Prism::LocalVariableOperatorWriteNode) || node.is_a?(Prism::InstanceVariableOperatorWriteNode)) || dated.include?(node.location.start_line)
    end

    # The lines where the rows say that a variable is given a Date.
    # @rbs rows: Array[Reassigned::LocalWrite | Results::Assignment]
    #: (Array[Reassigned::LocalWrite | Results::Assignment]) -> Hash[String, Set[Integer]]
    def self.dated(rows)
      found = {} #: Hash[String, Set[Integer]]
      rows.each { |row| (found[row.path] ||= Set.new) << row.line if row.type.include?("::Date") }
      found
    end

    # Whether the call shows no value of another class: one on a value with
    # no type has none itself, and a write such as `http.open_timeout = 5.seconds`
    # is the Duration, as the checker says. The reader is what shows one (given).
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.kept?(call) = call.receiver_type == "untyped" || call.name.match?(WRITER)

    # The readers that give a Duration where the signatures of a library say
    # a number, since code writes one there: `http.open_timeout = 5.seconds`,
    # or the same in a multiple write, an addition, a loop, or a send, for
    # which the checker gives no call. Such a write counts too where a library
    # says that the reader is a number and no literal shows that the value is
    # none: a member of a Struct, or an element of a list, may be a length. So
    # does a call of the writer whose value has no type. An
    # alias, or a delegate with a prefix, gives the value under another name.
    # @rbs calls: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    # @rbs library: ^(String) -> bool -- as scan takes it
    # @rbs numbers: Set[String] -- the names of a library's numbers that have a writer (Declarations#written_numbers)
    #: (Array[Parameters::Call], Hash[String, String], library: ^(String) -> bool, ?numbers: Set[String]) -> Set[String]
    def self.given(calls, texts, library:, numbers: Set.new)
      names = calls.filter_map { |call| call.name[WRITER, 1] if why(call, false, library) }.to_set #: Set[String]
      calls.each do |call|
        name = call.name[WRITER, 1]
        names << name if name && numbers.include?(name) && call.arguments.any? { _1.last.to_s.match?(LOOSE) } && (call.reached.empty? || call.reached.any? { from?(_1, library) })
      end
      handed = calls.filter_map { |call| call.name if call.arguments.any? { _1.last.to_s.include?(DURATION) } }.to_set #: Set[String]
      defs = handed.empty? ? [] : texts.flat_map { |path, text| DurationValues.scoped(text, path) }.select { |node, _| node.is_a?(Prism::DefNode) && handed.include?(node.name.to_s) } #: Array[[Prism::Node, String]]
      nodes, held = lengths(texts, defs)
      nodes.each { |node, scope| written(node).each { |name, value, whole| names << name if length?(whole, held, scope) && (value.nil? || length?(value, held, scope)) } }
      unseen = /[.:]\s*(?:#{Regexp.union(numbers.to_a)})\b|\b(?:#{Regexp.union(SENDS.map(&:to_s))})\b/ #: Regexp
      texts.each_value { |text| nodes_of(text).flat_map { written(_1) }.each { |name, value, _| names << name if numbers.include?(name) && !DurationValues::PLAIN.include?(value.class) } if text.match?(unseen) } unless numbers.empty?
      return names if names.empty?

      pairs = texts.each_value.select { |text| text.match?(/\balias|\bdelegate\b/) && names.any? { text.include?(_1) } }.flat_map { |text| nodes_of(text).flat_map { renames(_1) } }
      loop do
        more = pairs.filter_map { |from, to| to if names.include?(from) && !names.include?(to) }
        return names if more.empty?

        names.merge(more)
      end
    end

    # The readers whose value a write with no call of the writer changes, each
    # with the value where the text shows which one it takes, nil where it does
    # not, and all that the write is given.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[String, Prism::Node?, Prism::Node?]]
    def self.written(node)
      case node
      when Prism::MultiWriteNode
        value = node.value
        values = value.elements if value.is_a?(Prism::ArrayNode) && value.elements.none?(Prism::SplatNode)
        # A target with no value of its own gets nil, which is no length.
        found = [node.rest, *node.rights].compact.flat_map { targets(_1) }.map { [_1, nil, value] } #: Array[[String, Prism::Node?, Prism::Node?]]
        node.lefts.each_with_index { |target, at| targets(target).each { found << [_1, values && values[at], value] } unless values && values[at].nil? }
        found
      when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then [[node.read_name.to_s, node.value, node.value]]
      when Prism::ForNode then targets(node.index).map { [_1, nil, node.collection] }
      when Prism::CallNode
        name, given = node.arguments&.arguments
        return [] unless given && SENDS.include?(node.name) && (name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode))

        [name.unescaped[WRITER, 1]].compact.map { [_1, given, given] }
      else []
      end
    end
    private_class_method :written

    # The readers of what a target writes, in a target inside of it too.
    # @rbs target: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.targets(target)
      case target
      when Prism::CallTargetNode then [target.name.to_s[WRITER, 1]].compact
      when Prism::MultiTargetNode then [*target.lefts, target.rest, *target.rights].compact.flat_map { targets(_1) }
      when Prism::SplatNode then target.expression ? targets(target.expression) : []
      else []
      end
    end
    private_class_method :targets

    # Whether a value may be a length of time, or hold one: it comes from a
    # number with a unit, or from a name that holds one.
    # @rbs node: Prism::Node
    # @rbs held: Set[String]
    # @rbs scope: String
    #: (Prism::Node?, Set[String], String) -> bool
    def self.length?(node, held, scope) = DurationValues.of(node, scope).any? { _1 == DurationValues::LENGTH || held.include?(_1) }
    private_class_method :length?

    # The variables, the constants, and the methods whose value may be a
    # length, by name, with the parameters of a method that a call hands a
    # Duration, and the nodes of each text that writes a length or names one
    # of those. A text with neither gives a length no new name.
    # @rbs texts: Hash[String, String]
    # @rbs handed: Array[[Prism::Node, String]] -- defs, each with its scope
    #: (Hash[String, String], Array[[Prism::Node, String]]) -> [Array[[Prism::Node, String]], Set[String]]
    def self.lengths(texts, handed)
      held = handed.flat_map { |node, scope| node.is_a?(Prism::DefNode) && (all = node.parameters) ? DurationValues.parameters(all, scope) : [] }.to_set #: Set[String]
      nodes = [] #: Array[[Prism::Node, String]]
      given = [] #: Array[[String, Array[String]]]
      left = texts.to_a
      word = Regexp.union(UNITS, word_of(handed.filter_map { |node, _| node.name.to_s if node.is_a?(Prism::DefNode) }.to_set))
      loop do
        found, left = left.partition { |_, text| text.match?(word) }
        fresh = found.flat_map { |path, text| DurationValues.scoped(text, path) }
        nodes.concat(fresh)
        given.concat(fresh.flat_map { |node, scope| DurationValues.given(node, scope) })
        loop do
          more = given.filter_map { |name, from| name if !held.include?(name) && from.any? { _1 == DurationValues::LENGTH || held.include?(_1) } }
          break if more.empty?

          held.merge(more)
        end
        return [nodes, held] if found.empty? || held.empty?

        word = word_of(held)
      end
    end
    private_class_method :lengths

    # A local is read in its own text alone.
    # @rbs names: Set[String]
    #: (Set[String]) -> Regexp
    def self.word_of(names)
      said = names.reject { _1.include?(" ") }.map { Regexp.escape(_1) }
      said.empty? ? /(?!)/ : /(?<![\w@$])(?:#{said.join("|")})(?!\w)/
    end
    private_class_method :word_of

    # Each name of a method that the node gives another one, with that one.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[String, String]]
    def self.renames(node)
      case node
      when Prism::AliasMethodNode
        from, to = node.old_name, node.new_name
        from.is_a?(Prism::SymbolNode) && to.is_a?(Prism::SymbolNode) ? [[from.unescaped, to.unescaped]] : []
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        spelled = given.filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) } #: Array[String]
        return spelled.size == 2 ? [[spelled.fetch(1), spelled.fetch(0)]] : [] if node.name == :alias_method
        return [] unless node.name == :delegate && (options = given.last).is_a?(Prism::KeywordHashNode)

        said = options.elements.filter_map { |pair| [pair.key.slice.delete_suffix(":"), pair.value.slice.delete_prefix(":")] if pair.is_a?(Prism::AssocNode) }.to_h
        prefix = said["prefix"] or return []
        spelled.map { [_1, "#{prefix == "true" ? said["to"] : prefix.delete("\"'")}_#{_1}"] }
      else []
      end
    end
    private_class_method :renames

    # The method whose value the node may give, by its name: a call, a name
    # that is handed on, and a super of a def with that name. A key names no
    # method.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    #: (Prism::Node, Prism::Node) -> String?
    def self.reader(node, scope)
      case node
      when Prism::CallNode then node.name.to_s
      when Prism::SymbolNode, Prism::StringNode then node.unescaped unless node.is_a?(Prism::SymbolNode) && node.closing == ":"
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then node.read_name.to_s
      when Prism::SuperNode, Prism::ForwardingSuperNode then scope.is_a?(Prism::DefNode) ? scope.name.to_s : nil
      end
    end
    private_class_method :reader

    # @rbs text: String
    #: (String) -> Array[Prism::Node]
    def self.nodes_of(text) = under(Trees.parse(text).value)
    private_class_method :nodes_of

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.under(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end
    private_class_method :under

    # Why the value of the call may be of another class than the checker says,
    # or nil.
    # @rbs call: Parameters::Call
    # @rbs timed: bool
    # @rbs library: ^(String) -> bool
    #: (Parameters::Call, bool, ^(String) -> bool) -> String?
    def self.why(call, timed, library)
      return if PLAIN.include?(call.name) || bounds?(call)

      given = [*call.arguments.map(&:last), *call.keywords.values, call.spread].compact
      if given.any? { _1.include?(DURATION) }
        "it hands an ActiveSupport::Duration to #{call.name}, which Ruby's signatures do not know of," if call.reached.empty? || call.reached.any? { from?(_1, library) }
      elsif timed && given.any? { _1.match?(/\buntyped\b/) } && call.reached.any? { |one| DATED.key?(one) && (on = DATED[one]; on.nil? || call.receiver_type.to_s.match?(on)) }
        "it adds a value with no type to a Date, which gives a time where the value is an ActiveSupport::Duration,"
      elsif call.name == "sum" && given.any? { _1.include?("::Date") } && call.receiver_type.to_s.match?(/\buntyped\b|#{DURATION}/)
        "it adds values to a Date, which gives a time where one is an ActiveSupport::Duration,"
      end
    end

    # Whether a method is one of a library.
    # @rbs reached: String
    # @rbs library: ^(String) -> bool
    #: (String, ^(String) -> bool) -> bool
    def self.from?(reached, library) = library.call(reached[/\A(?:singleton\()?(?:::)?([\w:]+)/, 1].to_s)
    private_class_method :from?

    # Whether the call is Ruby's Timeout.timeout, which waits that long and
    # gives what its block gives.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.bounds?(call) = call.name == "timeout" && call.receiver_type == "singleton(::Timeout)"

    # Whether the checker refuses a sum with a Duration that runs. A call has
    # no column, so every call of the name on the line must agree.
    # @rbs diagnostic: Diagnostic
    # @rbs calls: Array[Parameters::Call] -- the calls on the diagnostic's line
    # @rbs text: String -- the text of its file
    # @rbs library: ^(String) -> bool -- as scan takes it
    # @rbs times: bool -- whether the app has loaded all of Active Support's times
    #: (Diagnostic, Array[Parameters::Call], String, library: ^(String) -> bool, ?times: bool) -> bool
    def self.runs?(diagnostic, calls, text, library:, times: false)
      message = diagnostic.message
      return true if times && beside?(message, calls)

      write = write_at(diagnostic, text)
      return write_runs?(write, message, calls) if write

      if (passed = PASSED.match(message))
        type = passed[1].to_s
        sums = calls.select { |call| call.arguments.any? { _1.last == type } }
        return lengths?(type) && sums.any? && sums.all? { takes?(_1.receiver_type, _1.name) }
      end
      return true if counts?(message, calls, library)

      refused = NO_OVERLOAD.match(message) or return false
      name = refused[1].to_s
      sums = calls.select { _1.name == name && takes?(_1.receiver_type, name) }
      takes?(refused[2], name) && sums.any? && sums.all? { |call| call.arguments.one? && call.spread.nil? && lengths?(call.arguments.fetch(0).last) }
    end

    # Whether the message refuses a time of another class beside a Time, as
    # in `Time.now - Time.current` and `at < Time.current`: Active Support
    # lets a Time order each of TIMES, and subtract it to a Float.
    # @rbs message: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> bool
    def self.beside?(message, calls)
      if (asked = ASKED.match(message))
        return false unless asked[2] == "::Time"

        given = calls.select { |call| call.arguments.any? { _1.last == asked[1] } }
        names = ORDERS
      else
        return false unless (refused = NO_OVERLOAD.match(message)) && refused[1] == "-" && refused[2] == "::Time"

        given = calls.select { _1.name == "-" && _1.receiver_type == "::Time" }
        names = ["-"]
      end
      given.any? && given.all? do |call|
        type = call.arguments.one? && call.spread.nil? ? call.arguments.fetch(0).last : ""
        names.include?(call.name) && call.receiver_type == "::Time" && (times?(type) || (call.name == "-" && lengths?(type)))
      end
    end
    private_class_method :beside?

    # @rbs type: String
    #: (String) -> bool
    def self.times?(type) = Results.arms(type).then { |arms| arms.any? && arms.all? { TIMES.include?(plain(_1)) } }
    private_class_method :times?

    # Whether the message refuses a Duration where a method of a library asks
    # for a whole number. A number's own methods are SIGNS's to answer: they
    # look at the class of what they get.
    # @rbs message: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs library: ^(String) -> bool
    #: (String, Array[Parameters::Call], ^(String) -> bool) -> bool
    def self.counts?(message, calls, library)
      asked = ASKED.match(message) or return false
      type = asked[1].to_s
      return false unless lengths?(type)

      arms = Results.arms(asked[2].to_s).map { plain(_1) }
      letter = arms.one? && arms.first.to_s.match?(LETTER)
      return false unless letter || (arms.any? { WHOLE.include?(_1) } && arms.all? { COUNTED.include?(_1) })

      given = calls.select { |call| [*call.arguments.map(&:last), *call.keywords.values].include?(type) }
      given.any? && given.all? do |call|
        on = Results.arms(call.receiver_type.to_s).map { _1[/\A(?:singleton\()?::([A-Z][\w:]*)/, 1] }
        letter ? bounds?(call) : on.none? { _1.nil? || NUMBERS.include?(_1) || !library.call(_1) }
      end
    end

    # The write such as `at += 1.hour` where the diagnostic stands: on its
    # value, as both checkers say it, or on the whole.
    # @rbs diagnostic: Diagnostic
    # @rbs text: String
    #: (Diagnostic, String) -> untyped
    def self.write_at(diagnostic, text)
      return unless text.lines[diagnostic.line - 1].to_s.match?(%r{[-+*/%]=})

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.find do |node|
        nodes.concat(node.compact_child_nodes)
        next false unless ADDS.any? { node.is_a?(_1) }

        write = node #: untyped
        [node, write.value].any? { [_1.location.start_line, _1.location.start_column] == [diagnostic.line, diagnostic.column] }
      end
    end

    # Whether such a write runs: `at += 1.hour`. The message names the type
    # of the value, or the class that it is written on.
    # @rbs write: untyped
    # @rbs message: String
    # @rbs calls: Array[Parameters::Call]
    #: (untyped, String, Array[Parameters::Call]) -> bool
    def self.write_runs?(write, message, calls)
      sign = write.binary_operator.to_s
      if (passed = PASSED.match(message))
        # Of the signatures of Ruby, only a Time's and a Date's `+` say so.
        return sign == "+" && lengths?(passed[1].to_s)
      end
      refused = NO_OVERLOAD.match(message) or return false
      value = write.value
      return false unless refused[1] == sign && takes?(refused[2], sign) && value.is_a?(Prism::CallNode)

      rows = calls.select { _1.name == value.name.to_s }
      rows.any? && rows.all? { |call| call.reached.any? && call.reached.all? { _1.match?(LENGTHS) } }
    end

    # Whether the message may be such a refusal, by its words alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.speaks?(diagnostic)
      asked = ASKED.match(diagnostic.message)
      return true if asked && (asked[1].to_s.include?(DURATION) || (asked[2] == "::Time" && times?(asked[1].to_s)))

      refused = NO_OVERLOAD.match(diagnostic.message) or return false
      takes?(refused[2], refused[1].to_s)
    end

    # Whether the type is a Duration, or one or a number: a nil is refused
    # for itself.
    # @rbs type: String
    #: (String) -> bool
    def self.lengths?(type)
      arms = Results.arms(type).map { plain(_1) }
      arms.include?(DURATION.delete_prefix("::")) && arms.all? { _1 == DURATION.delete_prefix("::") || NUMBERS.include?(_1) }
    end

    # @rbs type: String?
    # @rbs name: String
    #: (String?, String) -> bool
    def self.takes?(type, name) = !type.nil? && Results.arms(type).all? { SIGNS.fetch(plain(_1), []).include?(name) }

    # The class of one arm of a type: a literal is of its own.
    # @rbs arm: String
    #: (String) -> String
    def self.plain(arm) = arm.match?(/\A-?\d+\z/) ? "Integer" : arm.delete_prefix("::")
  end
end
