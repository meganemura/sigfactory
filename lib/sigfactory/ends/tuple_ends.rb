# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose every exit is a new list of one
  # fixed length, out, and what the checker gave such a def in, its tuple
  # out. The checker types `[1, "a"]` as `Array[Integer | String]` where
  # nothing asks for a tuple, and then refuses `word.upcase` after
  # `count, word = pair`, which runs. Declared as `[untyped, untyped]`, the
  # method has the checker read each element at its place.
  #
  # The rule is an allowlist (SIGFACTORY_TUPLE_RESULTS=1, off by default).
  # Every value the def ends with or returns is written there as `[a, b]`
  # or `return a, b`, with no splat and the same number of elements, two or
  # more, or is nil, or the exit raises. Such a list has no other name when
  # the caller gets it, so nothing has put another value in it. A list in a
  # variable (`@pair ||= [a, b]`) or behind a call (`[a, b].freeze`) is not
  # read. A list whose elements are all literals of one kind, as
  # `[:id, :name]`, is a list of any length and keeps its Array type.
  #
  # A list can change once a caller has it, so the tuple stands only while
  # every use of a value of that type is a read (changed?), and goes back
  # to the Array type otherwise. It knows Prism and nothing of Steep or
  # files.
  module TupleEnds
    # A def of the rule: the line it opens on, its name, and how many
    # elements each list has.
    Found = Data.define(
      :line, #: Integer
      :name, #: String
      :size #: Integer
    )

    RAISES = %i[raise fail].freeze #: Array[Symbol]
    LITERALS = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode].freeze #: Array[Class]

    # The calls on a list that leave it as it was and give no other name of
    # it. After any other, as `shift` or `reverse!`, a place holds another
    # element than the type says, and `to_a` gives the list itself as an
    # Array, on which the next call may do that unseen.
    READS = %i[[] fetch at dig first last size length count empty? any? all? none? one? include? index find_index join inspect to_s hash
               == != eql? ! nil? is_a? kind_of? instance_of? respond_to? frozen? each each_with_index each_entry reverse_each map collect flat_map
               filter_map select filter reject find detect partition each_with_object reduce inject sum min max minmax sort sort_by
               zip + - & | * compact reverse rotate uniq take drop values_at to_h dup clone].freeze #: Array[Symbol]

    # The reads by a place. The checker takes an untyped place for the
    # first one.
    PLACED = %w[[] fetch at dig values_at].freeze #: Array[String]

    # The reads a tuple answers with no argument alone, where an Array's
    # take a count: `pair.first(1)` runs, and the checker refuses it.
    COUNTED = %w[first last].freeze #: Array[String]

    # The reads that Ruby may answer by handing the list to the argument's
    # own `==`, where the argument answers to_ary.
    COMPARED = %w[== != eql?].freeze #: Array[String]

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("def ")

      parsed = Trees.of(text)
      return [] unless parsed.success?

      found = [] #: Array[Found]
      queue = [parsed.value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        size = size_of(node) or next
        found << Found.new(line: node.location.start_line, name: node.name.to_s, size: size)
      end
      found.sort_by(&:line)
    end

    # The one length of the lists the def gives, nil where it is none of
    # the rule's.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Integer?
    def self.size_of(node)
      exits = ends(node.body) + returned(node.body)
      lists = exits.filter_map { _1 unless _1.is_a?(Symbol) } #: Array[Array[Prism::Node]]
      return nil if lists.empty? || exits.include?(:other)
      return nil if lists.any? { |list| list.size < 2 || list.any? { _1.is_a?(Prism::SplatNode) } }
      return nil if lists.all? { |list| alike?(list) }
      return nil if lists.any? { |list| list.any? { nested?(_1) } }

      sizes = lists.map(&:size).uniq
      sizes.size == 1 ? sizes.first : nil
    end

    # Whether the elements are literals of one kind.
    # @rbs list: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.alike?(list) = LITERALS.any? { |kind| list.all?(kind) }

    # Whether an element is a list that would be a tuple too. It keeps its
    # Array type, so `(count, word), kind = nested` would be refused.
    # @rbs element: Prism::Node
    #: (Prism::Node) -> bool
    def self.nested?(element) = element.is_a?(Prism::ArrayNode) && element.elements.size > 1 && !alike?(element.elements)

    # The values a body ends with: the elements of a list, or the pairs of
    # a hash where kind asks for hashes, :nil, :none for
    # an exit that gives no value here, or :other.
    # @rbs node: Prism::Node?
    # @rbs kind: singleton(Prism::ArrayNode) | singleton(Prism::HashNode)
    #: (Prism::Node?, ?singleton(Prism::ArrayNode) | singleton(Prism::HashNode)) -> Array[Array[Prism::Node] | Symbol]
    def self.ends(node, kind = Prism::ArrayNode)
      case node
      when nil, Prism::NilNode then [:nil]
      when Prism::StatementsNode then ends(node.body.last, kind)
      when Prism::ParenthesesNode then ends(node.body, kind)
      when Prism::ArrayNode, Prism::HashNode then node.is_a?(kind) ? [node.elements] : [:other]
      when Prism::ReturnNode then [:none]
      when Prism::IfNode then ends(node.statements, kind) + ends(node.subsequent, kind)
      when Prism::UnlessNode then ends(node.statements, kind) + ends(node.else_clause, kind)
      when Prism::ElseNode then ends(node.statements, kind)
      when Prism::CaseNode
        node.conditions.flat_map { ends(_1.statements, kind) } + ends(node.else_clause, kind)
      when Prism::CallNode
        node.receiver.nil? && node.block.nil? && RAISES.include?(node.name) ? [:none] : [:other]
      else [:other]
      end
    end

    # The values of each `return` written in the def, those of a block or a
    # lambda in it included, since the text of a lambda does not say where
    # its return leads.
    # @rbs body: Prism::Node?
    # @rbs kind: singleton(Prism::ArrayNode) | singleton(Prism::HashNode)
    #: (Prism::Node?, ?singleton(Prism::ArrayNode) | singleton(Prism::HashNode)) -> Array[Array[Prism::Node] | Symbol]
    def self.returned(body, kind = Prism::ArrayNode)
      return [] unless body

      found = [] #: Array[Array[Prism::Node] | Symbol]
      queue = [body] #: Array[Prism::Node]
      while (node = queue.shift)
        next if node.is_a?(Prism::DefNode)

        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::ReturnNode)

        values = node.arguments&.arguments || []
        found.concat(values.size > 1 ? [kind == Prism::ArrayNode ? values : :other] : ends(values.first, kind))
      end
      found
    end

    # What the method is declared as while the checker reads the elements,
    # nil beside it where the type it has now holds nil.
    # @rbs size: Integer
    # @rbs type: String
    #: (Integer, String) -> String
    def self.asked(size, type)
      list = "[#{Array.new(size, "untyped").join(", ")}]"
      Results.spelled(type).include?("nil") ? "#{list} | nil" : list
    end

    # The one tuple that holds each value, place by place, with nil beside
    # it where a value is nil. nil where a value is anything else, where a
    # place has no type, or where some of the values are nil at a place and
    # others are not: with `[row, nil]` and `[nil, error]` a caller that has
    # tested one name knows the other, and no type says so.
    # @rbs values: Array[String]
    # @rbs size: Integer
    #: (Array[String], Integer) -> String?
    def self.joined(values, size)
      every = values.reject { _1 == "bot" }.flat_map { Results.spelled(_1) }.uniq
      lists = (every - ["nil"]).map { places(_1) }
      return nil if lists.empty? || lists.any? { _1.nil? || _1.size != size }

      places = lists.compact.transpose
      return nil if places.any? { |types| types.map { Results.spelled(_1).include?("nil") }.uniq.size > 1 }

      columns = places.map { Results.union(_1) }
      return nil if columns.any? { Results.unwritten(_1) }

      list = "[#{columns.join(", ")}]"
      every.include?("nil") ? "#{list} | nil" : list
    end

    # Whether the tuple says of its elements what the Array type says of
    # them together. The checker reads an element another way where it is
    # asked for an untyped one, as a generic call whose block decides its
    # type, and a tuple that lost a type that way does not replace the
    # Array.
    # @rbs tuple: String
    # @rbs array: String
    #: (String, String) -> bool
    def self.same?(tuple, array)
      listed = Results.spelled(tuple)
      kept = Results.spelled(array)
      return false unless listed.include?("nil") == kept.include?("nil")

      # The checker takes `return a, b` as a tuple unasked.
      held = (kept - ["nil"]).map { |arm| places(arm) || (Results.arms_of_arguments(arm) if arm.start_with?("::Array[")) }
      return false if held.empty? || held.any?(&:nil?)

      arms = (listed - ["nil"]).flat_map { places(_1) || [] }.flat_map { Results.spelled(_1) }
      arms.to_set == held.compact.flatten.flat_map { Results.spelled(_1) }.to_set
    end

    # The types of a tuple's places, nil for any other type.
    # @rbs type: String
    #: (String) -> Array[String]?
    def self.places(type)
      type.start_with?("[") && type != "[]" ? Results.arms_of_arguments(type) : nil
    end

    # The calls of a text that pass a block which may change the list or an
    # element of it: `&:shift`, or `&` with anything but the name of a read.
    # Each is the line the call starts on and its name.
    # @rbs text: String
    #: (String) -> Array[[Integer, String]]
    def self.passed(text)
      return [] unless text.include?("&")

      found = [] #: Array[[Integer, String]]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode)

        block = node.block
        next unless block.is_a?(Prism::BlockArgumentNode)

        named = block.expression
        found << [node.location.start_line, node.name.to_s] unless named.is_a?(Prism::SymbolNode) && READS.include?(named.unescaped.to_sym)
      end
      found
    end

    # The names of the methods whose value a call of a text may spread, as
    # `takes(*pair)`. The checker takes the places of such a list for the
    # arguments of an Array and refuses the call.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.spread(text)
      return [] unless text.include?("*")

      found = [] #: Array[String]
      queue = [[Trees.of(text).value, false]] #: Array[[Prism::Node, bool]]
      while (node, within = queue.shift)
        within ||= node.is_a?(Prism::SplatNode)
        found << node.name.to_s if within && node.is_a?(Prism::CallNode)
        queue.concat(node.compact_child_nodes.map { [_1, within] })
      end
      found
    end

    # The locals of a text whose value may get a name the checker does not
    # hold as the same list: `other = given || pair`, `$kept = pair`, a name
    # in a pattern, or the value of a block. Code may change the list there
    # with no word from the checker. Each scope has the lines it spans, the
    # names, and whether one of them is a parameter of a block or a target of
    # a multiple write, which no write of a local names.
    Scope = Data.define(
      :lines, #: Range[Integer]
      :names, #: Set[String]
      :blocks #: bool
    )

    # @rbs text: String
    # @rbs reads: Array[Symbol]
    #: (String, ?Array[Symbol]) -> Array[Scope]
    def self.scopes(text, reads = READS)
      root = Trees.of(text).value
      found = [] #: Array[Scope]
      queue = [root] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) || node.is_a?(Prism::ProgramNode)

        names = Set.new #: Set[String]
        given = Set.new #: Set[String]
        renamed(node.is_a?(Prism::DefNode) ? node.body : node.statements, true, names, given, reads)
        found << Scope.new(lines: node.location.start_line..node.location.end_line, names: names, blocks: names.intersect?(given))
      end
      found
    end

    # The one local that is the node, parentheses aside.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.local(node)
      case node
      when Prism::LocalVariableReadNode then node.name.to_s
      when Prism::ItLocalVariableReadNode then "it"
      when Prism::ParenthesesNode then local(node.body)
      when Prism::StatementsNode then node.body.size == 1 ? local(node.body.first) : nil
      end
    end

    # Adds each local of an ensure clause that is not the receiver of a
    # read. The checker reads the clause after a `return` with the locals
    # untyped, so no type there says that the list changes.
    # @rbs node: Prism::Node
    # @rbs names: Set[String]
    # @rbs reads: Array[Symbol]
    #: (Prism::Node, Set[String], Array[Symbol]) -> void
    def self.last_uses(node, names, reads)
      queue = [node] #: Array[Prism::Node]
      while (part = queue.shift)
        rest = part.compact_child_nodes
        rest -= [part.receiver] if part.is_a?(Prism::CallNode) && local(part.receiver) && reads.include?(part.name) && !COMPARED.include?(part.name.to_s)
        queue.concat(rest)
        name = part.is_a?(Prism::LocalVariableReadNode) || part.is_a?(Prism::ItLocalVariableReadNode) ? local(part) : nil
        names << name if name
      end
    end

    # Whether the operand of a `when` only looks at the value it is asked
    # about: a literal, a range of them, or a class or module by its name.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.still?(node)
      case node
      when nil, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode then true
      when Prism::RangeNode then still?(node.left) && still?(node.right)
      when Prism::ConstantReadNode then node.name.match?(/[a-z]/)
      when Prism::ConstantPathNode then node.name.to_s.match?(/[a-z]/)
      else false
      end
    end

    # Adds the locals read where their value may get another name. gone says
    # that nothing in the scope holds the node's value afterwards: it is
    # dropped, tested, or what the def gives back.
    # @rbs node: Prism::Node?
    # @rbs gone: bool
    # @rbs names: Set[String]
    # @rbs given: Set[String]
    # @rbs reads: Array[Symbol]
    #: (Prism::Node?, bool, Set[String], Set[String], Array[Symbol]) -> void
    def self.renamed(node, gone, names, given, reads)
      parts = ->(nodes, each_gone) { nodes.each { |part| renamed(part, each_gone, names, given, reads) } }
      case node
      when nil, Prism::DefNode then nil
      when Prism::LocalVariableReadNode then names << node.name.to_s unless gone
      # A local that `a, b = pair, 1`, a `for`, or a pattern writes, which
      # the checkers name no write of, as they name none of a parameter.
      when Prism::LocalVariableTargetNode then given << node.name.to_s
      when Prism::ItLocalVariableReadNode then names << "it" unless gone
      when Prism::StatementsNode
        parts.call(node.body[...-1] || [], true)
        renamed(node.body.last, gone, names, given, reads)
      when Prism::ParenthesesNode, Prism::ElseNode then parts.call(node.compact_child_nodes, gone)
      when Prism::IfNode, Prism::UnlessNode
        renamed(node.predicate, true, names, given, reads)
        parts.call(node.compact_child_nodes - [node.predicate], gone)
      when Prism::CaseNode
        # Ruby hands the value to `===` of each operand, and a method object
        # or a proc runs its code with it.
        still = node.conditions.all? { |each| each.is_a?(Prism::WhenNode) && each.conditions.all? { still?(_1) } }
        renamed(node.predicate, still, names, given, reads)
        node.conditions.each do |each|
          parts.call(each.compact_child_nodes, gone)
        end
        renamed(node.else_clause, gone, names, given, reads)
      when Prism::AndNode
        # The left side is the value only where it is nil or false.
        renamed(node.left, true, names, given, reads)
        renamed(node.right, gone, names, given, reads)
      when Prism::OrNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode
        parts.call(node.compact_child_nodes, gone)
      when Prism::ReturnNode, Prism::EmbeddedStatementsNode, Prism::InterpolatedStringNode, Prism::WhileNode, Prism::UntilNode
        parts.call(node.compact_child_nodes, true)
      # `**hash` hands on a copy.
      when Prism::AssocSplatNode then renamed(node.value, true, names, given, reads)
      when Prism::ArgumentsNode then parts.call(node.arguments, gone)
      when Prism::EnsureNode then last_uses(node, names, reads)
      when Prism::SplatNode then node.expression && !local(node.expression) ? renamed(node.expression, false, names, given, reads) : nil
      when Prism::CallNode
        # What a call takes has a type, which changed? asks about.
        name = local(node.receiver)
        if name
          names << name unless reads.include?(node.name)
        else
          renamed(node.receiver, false, names, given, reads)
        end
        # A list that a call spreads is one the checker refuses.
        node.arguments&.arguments&.each do |part|
          spread = part.is_a?(Prism::SplatNode) ? local(part.expression) : nil
          names << spread if spread
          renamed(part, !local(part).nil?, names, given, reads)
        end
        renamed(node.block, false, names, given, reads)
      when Prism::MultiWriteNode
        renamed(node.value, node.value.is_a?(Prism::LocalVariableReadNode), names, given, reads)
        parts.call(node.compact_child_nodes - [node.value], false)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
        names << node.name.to_s unless gone
        renamed(node.value, false, names, given, reads)
      when Prism::BlockNode, Prism::LambdaNode
        queue = [node.parameters].compact #: Array[Prism::Node]
        queue.each do |part|
          queue.concat(part.compact_child_nodes)
          case part
          when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
               Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
            given << part.name.to_s
          when Prism::NumberedParametersNode then given.merge((1..part.maximum).map { "_#{_1}" })
          when Prism::ItParametersNode then given << "it"
          end
        end
        parts.call(node.compact_child_nodes, false)
      else parts.call(node.compact_child_nodes, false)
      end
    end

    # The writes that keep a value where no type says what the code reads
    # later, as `$kept = pair` or `LIST[0] ||= pair`.
    STORES = [
      Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode,
      Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode,
      Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
      Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode,
      Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::MultiWriteNode
    ].freeze #: Array[singleton(Prism::Node)]

    # The names of the methods called in the value of such a write. The
    # value of the write is the list too, so `def both = $kept = pair` gives
    # a list that has another name.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.stored(text)
      found = Set.new #: Set[String]
      queue = [[Trees.of(text).value, false]] #: Array[[Prism::Node, bool]]
      while (node, within = queue.shift)
        within ||= STORES.include?(node.class) && !(node.is_a?(Prism::MultiWriteNode) && node.lefts.all?(Prism::LocalVariableTargetNode))
        found << node.name.to_s if within && node.is_a?(Prism::CallNode)
        queue.concat(node.compact_child_nodes.map { [_1, within] })
      end
      found
    end

    # Whether one of the methods of those names gives a value of the type.
    # @rbs type: String
    # @rbs results: Array[Results::Result]
    # @rbs stored: Set[String]
    #: (String, Array[Results::Result], Set[String]) -> bool
    def self.kept?(type, results, stored)
      lists = Results.spelled(type) - ["nil"]
      results.any? { |row| stored.include?(row.name) && [row.body, *row.returns].any? { |given| lists.any? { given.include?(_1) } } }
    end

    # Whether a local that holds a value of the tuple may have another name
    # (scopes). writes are the writes of locals and calls the calls the
    # checker found, in the texts the scopes are of.
    # @rbs tuple: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs scopes: Hash[String, Array[Scope]]
    #: (String, Array[Parameters::Call], Array[Reassigned::LocalWrite], Hash[String, Array[Scope]]) -> bool
    def self.renamed?(tuple, calls, writes, scopes)
      lists = Results.spelled(tuple) - ["nil"]
      held = ->(type) { lists.any? { type.to_s.include?(_1) } }
      around = ->(row) { (scopes[row.path] || []).select { |scope| scope.lines.cover?(row.line) } }
      return true if writes.any? { |row| held.call(row.type) && around.call(row).any? { _1.names.include?(row.name) } }

      calls.any? { |row| row.receiver == "lvar" && held.call(row.receiver_type) && around.call(row).any?(&:blocks) }
    end

    # Whether some use of the tuple is one its places may not stand after,
    # or one the checker refuses though it runs. The list is new at each
    # call of the method, so only what is done to a value of this type
    # counts: the rule asks each call on it to be a read, and that it is
    # neither passed on nor kept in an instance variable, where code that
    # does not hold it as this type may change it. A tuple in another type,
    # as in a list of them, counts as the tuple.
    # @rbs tuple: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs kept: Array[Results::Assignment]
    # @rbs passed: Set[[String, Integer, String]]
    #: (String, Array[Parameters::Call], Array[Results::Assignment], Set[[String, Integer, String]]) -> bool
    def self.changed?(tuple, calls, kept, passed)
      lists = Results.spelled(tuple) - ["nil"]
      held = ->(type) { lists.any? { type.to_s.include?(_1) } }
      return true if kept.any? { held.call(_1.type) }

      calls.any? do |call|
        next true if call.arguments.any? { held.call(_1.last) } || call.keywords.any? { |_, type| held.call(type) }
        next false unless held.call(call.receiver_type)
        next true if passed.include?([call.path, call.line, call.name]) || !READS.include?(call.name.to_sym)
        next true if COUNTED.include?(call.name) && (!call.arguments.empty? || call.spread)

        next true if COMPARED.include?(call.name) && (call.spread || call.arguments.any? { |_, type| (Results.arms(type) - ["nil"]).any? { |arm| !arm.start_with?("[", "::Array[") } })

        PLACED.include?(call.name) && (call.spread || call.arguments.any? { _1.last == "untyped" }) ? true : false
      end
    end
  end
end
