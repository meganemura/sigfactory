# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "changed_reads"
require_relative "named_writes"
require_relative "doubts/collection_flow"
require_relative "next_values"
require_relative "outline"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # The defs that read a value again where it may not be the one that an
  # earlier read gave.
  #
  # The checker takes some readers to give the same value twice, so a test of
  # the first read narrows the second: a reader that a signature writes as an
  # attribute or marks pure, such as URI::Generic#host, and `[]` of a Hash or
  # an Array. It forgets that after a call on the same receiver, and not
  # after one that reaches the object by another way: another local that
  # holds it, or a method it was handed to. During body inference sigfactory
  # writes its own readers without the mark (Workspace#settle), and cannot do
  # so for the signatures of others. A result or a written value may stand on
  # such a read only where the text shows that nothing between the two can
  # change an object.
  #
  # ChangedReads asks for a change it can name, since a finding needs a
  # reason. Here what cannot be read counts as a change.
  #
  # Pure: the text, the checker's calls, and the names of the readers in, the
  # defs out, with the lines that carry a value out of them. It knows Prism
  # and nothing of the checker or files.
  module RepeatedReads
    # What the checkers take to be pure with no mark in a signature.
    KNOWN = Set["::Hash#[]", "::Array#[]"].freeze #: Set[String]

    # The classes whose methods change no object but their own, which holds
    # no other: a call of one is no change of what a reader gives.
    VALUES = Set["::String", "::Symbol", "::Integer", "::Float", "::NilClass", "::TrueClass", "::FalseClass"].freeze #: Set[String]

    # The methods of a String that change it in place.
    IN_PLACE = %i[<< concat prepend replace insert clear setbyte append_as_bytes []=].to_set.freeze #: Set[Symbol]

    # Methods of Ruby's library that change nothing a reader gives. Each body
    # was read in Ruby 3.4 and 4.0: it asks its own variables, and
    # Net::HTTP#proxy? keeps the proxy it finds, which no other reader gives.
    STILL = Set["::URI::Generic#userinfo", "::URI::Generic#hostname", "::URI::Generic#absolute?", "::URI::Generic#relative?", "::URI::Generic#to_s",
                "::URI::HTTP#request_uri", "::URI::HTTP#authority", "::URI::HTTP#origin",
                "::Net::HTTP#proxy?", "::Net::HTTP#use_ssl?", "::Net::HTTP#started?"].freeze #: Set[String]

    # Writers of that library that set the one variable their reader gives,
    # with the reader's name.
    ONE_READER = %w[scheme path query fragment].to_h { ["::URI::Generic##{_1}=", _1] }.freeze #: Hash[String, String]

    # The calls that say something of their receiver or their argument to
    # the checker, whatever the receiver's type.
    ASKS = %i[nil? is_a? kind_of? instance_of? == != === ! eql? equal? < <= present? blank? presence].to_set.freeze #: Set[Symbol]

    # Arguments that hold no object of the app.
    PLAIN = [Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::NilNode].freeze #: Array[singleton(Prism::Node)]

    # What Ruby's own methods, and Ruby itself, may call on a value they are
    # given: `"a" + one` asks it for to_str, and `format("%s", one)` for to_s.
    CONVERSIONS = %i[to_s to_str to_sym inspect to_ary to_a to_hash to_h to_int to_i to_f to_r to_c to_proc to_path to_io coerce exception hash eql? == === != <=> =~
                     < > <= >= + each begin end size write call method_missing respond_to? respond_to_missing?].freeze #: Array[Symbol]

    # The calls that change nothing but ask their receiver by another name.
    ANSWERED_BY = {
      :!= => %i[== method_missing], :respond_to? => %i[respond_to_missing?], :blank? => %i[empty? respond_to? respond_to_missing? method_missing],
      :present? => %i[blank? empty? respond_to? respond_to_missing? method_missing], :presence => %i[present? blank? empty? respond_to? respond_to_missing? method_missing]
    }.freeze #: Hash[Symbol, Array[Symbol]]

    # A def that reads a value again: why its result has no type, and the
    # lines that carry a value in it.
    Found = Data.define(
      :why, #: String
      :lines #: Set[Integer]
    )

    # The defs, by path and first line. calls are the checker's, and pure
    # names the readers as the checker names what a call reached.
    # @rbs texts: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs pure: Set[String]
    # @rbs defined: Names -- the names that the texts of the project define
    #: (Hash[String, String], Array[Parameters::Call], Set[String], ?Names) -> Hash[[String, Integer], Found]
    def self.of(texts, calls, pure, defined = Names.of(texts))
      found = {} #: Hash[[String, Integer], Found]
      reading = calls.select { |call| call.reached.any? { pure.include?(_1) } }.to_set(&:path)
      return found if reading.empty?

      raises = ChangedReads.own_raise?(texts.values)
      by_place = ChangedReads.places(calls)
      texts.each do |path, text|
        next unless reading.include?(path)

        code = Code.new(path, text, by_place, pure, Set.new, {}, ChangedReads::Effects.new({}, by_place, pure, Set.new, {}))
        code.found(defined, raises).each { |line, each| found[[path, line]] = each }
      end
      found
    end

    # The reads of the steady results (SteadyResults) that the checker took as
    # not nil after a test, where a node between the two may give another
    # value: it writes a variable that the reader's body reads, in the text or
    # through the project's own methods (NamedWrites). Any call that cannot be
    # read counted before, as it does for a type (of), and then
    # `return unless note` held for nothing past a `log("sent")`. Of a read
    # that is passed on, or given back, the checker may have refused nothing,
    # so there only a node that names the object counts. read_only names the
    # methods that change nothing.
    # @rbs texts: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs steady: Set[String]
    # @rbs read_only: Set[String]
    #: (Hash[String, String], Array[Parameters::Call], Set[String], Set[String]) -> Array[ChangedReads::Read]
    def self.unsure(texts, calls, steady, read_only)
      reading = calls.select { |call| call.reached.any? { steady.include?(_1) } }.to_set(&:path)
      return [] if reading.empty?

      defined = Names.of(texts)
      raises = ChangedReads.own_raise?(texts.values)
      by_place = ChangedReads.places(calls)
      effects = ChangedReads::Effects.new({}, by_place, steady, Set.new, {})
      named = NamedWrites.new(texts, by_place)
      texts.sort.flat_map { |path, text| reading.include?(path) ? Bodies.new(path, text, by_place, steady, read_only, {}, effects).unsure(defined, raises, named) : [] }
    end

    # What the rounds of a run withhold. A def without its type can take the
    # types away that showed its read, and get its own back in the next
    # round, and so on for ever: one that is withheld a second time stays so.
    class Rounds
      # @rbs @last: Hash[[String, Integer], Found]
      # @rbs @before: Set[[String, Integer]]
      # @rbs @kept: Hash[[String, Integer], Found]

      def initialize #: void
        @last = {}
        @before = Set.new
        @kept = {}
      end

      # @rbs found: Hash[[String, Integer], Found]
      #: (Hash[[String, Integer], Found]) -> Hash[[String, Integer], Found]
      def add(found)
        found.each { |place, each| @kept[place] ||= each if @before.include?(place) && !@last.key?(place) }
        @before.merge(found.keys)
        @last = found
        found.merge(@kept)
      end
    end

    # The names that the texts give a method: one that changes nothing
    # elsewhere may do so where a text defines a method under it, with a def,
    # an alias, define_method, a delegate, or in a string of code.
    class Names
      # @rbs @names: Set[Symbol]
      # @rbs @patterns: Array[Regexp]
      # @rbs @asked: Hash[Symbol, bool]

      READERS = %w[attr attr_reader attr_accessor].freeze #: Array[String]

      # A definition whose name the text computes may give any that its text
      # spells.
      # @rbs texts: Hash[String, String]
      #: (Hash[String, String]) -> Names
      def self.of(texts)
        names = Set.new #: Set[Symbol]
        patterns = [] #: Array[Regexp]
        definitions = Redefined.definitions(texts)
        definitions.each do |each|
          # A reader that Ruby makes only gives a variable.
          (each.names || []).each { |name| name.is_a?(Regexp) ? patterns << name : (names << name.to_sym unless !name.valid_encoding? || (READERS.include?(each.label) && !name.end_with?("="))) }
        end
        computed = definitions.select { _1.names.nil? && !_1.label.start_with?("prepend", "extend", "load of") }.to_set(&:path)
        texts.each do |path, text|
          pending = [Trees.of(text).value] #: Array[Prism::Node]
          pending.each do |node|
            names << node.name if node.is_a?(Prism::DefNode)
            code = Outline.code(node)
            pending << Trees.parse(code).value if code&.match?(/\bdef\b|\balias|define_/)
            names << node.unescaped.to_sym if computed.include?(path) && (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.valid_encoding?
            pending.concat(node.compact_child_nodes)
          end
        end
        new(names, patterns)
      end

      # @rbs names: Set[Symbol]
      # @rbs patterns: Array[Regexp]
      #: (Set[Symbol], Array[Regexp]) -> void
      def initialize(names, patterns)
        @names = names
        @patterns = patterns
        @asked = {} #: Hash[Symbol, bool]
      end

      #: (Symbol) -> bool
      def include?(name) = @asked.fetch(name) { @asked[name] = @names.include?(name) || @patterns.any? { name.to_s.match?(_1) } }
    end

    # One file's defs.
    class Code < ChangedReads::Code
      # @rbs @defined: Names
      # @rbs @raises: bool

      # @rbs defined: Names
      # @rbs raises: bool -- whether a text gives a method the name raise
      #: (Names, bool) -> Hash[Integer, Found]
      def found(defined, raises)
        @defined = defined
        @raises = raises
        found = {} #: Hash[Integer, Found]
        each_def(@root) do |definition|
          read = changed_read(definition) or next
          node, change = read
          lines = Set.new #: Set[Integer]
          NextValues.carriers(definition, definition, lines)
          why = "it reads `#{node.location.slice.lines.first.to_s.strip}` again at line #{node.location.start_line}, and #{describe(change)} on line #{change.location.start_line} may change it"
          found[definition.location.start_line] ||= Found.new(why:, lines:)
        end
        found
      end

      private

      # The first read of the def that an earlier one narrows for the
      # checker, with a node that may change an object between the two.
      # @rbs definition: Prism::DefNode
      #: (Prism::DefNode) -> [Prism::Node, Prism::Node]?
      def changed_read(definition)
        nodes = body_nodes(definition)
        reads = {} #: Hash[String, Array[Prism::Node]]
        nodes.each do |node|
          key = pure_read(node)
          (reads[key] ||= []) << node if key
        end
        reads.each do |key, same|
          same.each do |node|
            next if dropped?(node)

            same.each do |earlier|
              next if earlier.equal?(node) || !before?(earlier, node, node) || !narrows?(earlier)

              change = change_between(nodes, key, earlier, node)
              return [node, change] if change
            end
          end
        end
        nil
      end

      # Whether the read is only handed to a writer that takes nil too
      # (ONE_READER), in a statement whose value nobody takes, as in
      # `link.scheme = uri.scheme`. No type of the project comes from what the
      # read gives there.
      # @rbs read: Prism::Node
      #: (Prism::Node) -> bool
      def dropped?(read)
        call = @parents[read]
        call = @parents[call] if call.is_a?(Prism::ArgumentsNode)
        return false unless call.is_a?(Prism::CallNode) && !call.receiver.equal?(read) && !@defined.include?(call.name)

        statements = @parents[call]
        return false unless statements.is_a?(Prism::StatementsNode) && !statements.body.last.equal?(call)

        reached = calls_at(call).flat_map(&:reached)
        !reached.empty? && reached.all? { ONE_READER.key?(_1) }
      end

      # Whether the checker may learn something of the value from the way the
      # read stands: in a condition, through what a condition asks. A read
      # that only passes the value on, or calls a method on it that says
      # nothing of it, tells the next read nothing: that one has the type the
      # signature gives, which holds whatever ran between.
      # @rbs read: Prism::Node
      #: (Prism::Node) -> bool
      def narrows?(read)
        return true unless read.is_a?(Prism::CallNode)

        child = read #: Prism::Node
        while (parent = @parents[child])
          case parent
          when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode, Prism::CaseNode, Prism::CaseMatchNode
            return true if parent.predicate.equal?(child)
          when Prism::AndNode, Prism::OrNode then return true if parent.left.equal?(child)
          when Prism::WhenNode then return true unless parent.statements.equal?(child)
          when Prism::MatchRequiredNode then return true
          when Prism::CallNode
            return false unless parent.receiver.equal?(child) ? says?(parent) : ASKS.include?(parent.name)
          when Prism::StatementsNode then return false unless parent.body.last.equal?(child)
          when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::EmbeddedStatementsNode,
               Prism::InstanceVariableWriteNode, Prism::SuperNode, Prism::YieldNode
            return false
          end
          child = parent
        end
        false
      end

      # Whether a call may say something of its receiver: one of ASKS, one
      # with `&.`, or any call on a union, whose members the checker tells
      # apart by what each gives.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def says?(call)
        return true if ASKS.include?(call.name) || call.safe_navigation?

        types = calls_at(call).map { _1.receiver_type }
        types.empty? || types.any? { |type| type.nil? || type == "untyped" || type == "bool" || type.match?(/\||\?\z/) || !type.start_with?("::", "singleton(") }
      end

      # A read that the checker may narrow by an earlier one, by what it
      # names: a call of one of the readers, or `a.x ||= y`, after which `a.x`
      # is not nil.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> String?
      def pure_read(node)
        case node
        when Prism::CallNode
          rows = calls_at(node)
          value(node) if rows.empty? || rows.any? { |row| row.reached.any? { @pure.include?(_1) } }
        when Prism::CallOrWriteNode then named(node.receiver, node.read_name, [])
        when Prism::IndexOrWriteNode then node.block ? nil : named(node.receiver, :[], node.arguments&.arguments || [])
        end
      end

      # A node whose value the checker takes to stand, by its shape: a name,
      # a literal of such, or a call with no block on such; nil for another.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def value(node)
        case node
        when nil, Prism::SelfNode then "self"
        when Prism::LocalVariableReadNode then "lvar:#{node.name}"
        when Prism::InstanceVariableReadNode then "ivar:#{node.name}"
        when Prism::ItLocalVariableReadNode then "lvar:it"
        when Prism::ConstantReadNode, Prism::ConstantPathNode then "const:#{node.slice.delete_prefix("::")}"
        when Prism::StringNode, Prism::SymbolNode then node.unescaped.inspect
        when Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode then node.slice
        when Prism::CallNode then node.block ? nil : named(node.receiver, node.name, node.arguments&.arguments || [])
        when Prism::ParenthesesNode, Prism::StatementsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode,
             Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode
          parts = node.compact_child_nodes.map { value(_1) }
          return parts.first if parts.one? && [Prism::ParenthesesNode, Prism::StatementsNode].include?(node.class)

          "#{node.type}( #{parts.join(" ")} )" if parts.all?
        end
      end

      # @rbs receiver: Prism::Node?
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::Node?, Symbol, Array[Prism::Node]) -> String?
      def named(receiver, name, arguments)
        parts = [value(receiver), *arguments.map { value(_1) }]
        "#{name}( #{parts.join(" ")} )" if parts.all?
      end

      # A body that may run again, or later, may follow any node of the def but
      # one that runs once, before the earlier read.
      # @rbs nodes: Array[Prism::Node]
      # @rbs key: String
      # @rbs earlier: Prism::Node
      # @rbs read: Prism::Node
      #: (Array[Prism::Node], String, Prism::Node, Prism::Node) -> Prism::Node?
      def change_between(nodes, key, earlier, read)
        retried = nodes.any? { |node| node.is_a?(Prism::RetryNode) && again_after?(node, earlier, read) }
        again = loop_around(read, earlier) || retried
        first = retried ? nil : bodies(earlier)
        nodes.find do |node|
          # `a[x] ||= y` tells the next read of its value when it is done.
          next false if node.equal?(earlier)
          next holds_between?(node, earlier, read) && may_change?(node, key) && !left?(node, read) if inside?(read, node) || inside?(earlier, node)
          next false unless may_change?(node, key)

          next !(first && before?(node, earlier, read) && first.none? { inside?(node, _1) }) if again

          before?(earlier, node, read) && before?(node, read, read) && !other_branch?(node, read) && !left?(node, read)
        end
      end

      # Whether a `retry` runs one of the reads again: it goes back to the
      # `begin` whose rescue it stands in, and to nothing outside.
      # @rbs node: Prism::RetryNode
      # @rbs earlier: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::RetryNode, Prism::Node, Prism::Node) -> bool
      def again_after?(node, earlier, read)
        child = node #: Prism::Node
        while (parent = @parents[child])
          return inside?(earlier, parent) || inside?(read, parent) if parent.is_a?(Prism::BeginNode) && child.is_a?(Prism::RescueNode)

          child = parent
        end
        true
      end

      # Whether a node that holds one of the reads, or both, runs between
      # them. A call runs after its receiver and its arguments and before its
      # block, so it comes after a test in the ones, as in `clear(uri, uri.host
      # || (return "x"))`, and before a read in the other. An earlier read with
      # no condition around it in the node tests nothing.
      # @rbs node: Prism::Node
      # @rbs earlier: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node, Prism::Node) -> bool
      def holds_between?(node, earlier, read)
        block = node.is_a?(Prism::CallNode) || node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) ? node.block : nil
        block = nil unless block.is_a?(Prism::BlockNode)
        return false if inside?(read, node) && !(block && inside?(read, block))
        return before?(earlier, node, read) unless inside?(earlier, node)
        return false if block && inside?(earlier, block) && inside?(read, block)

        current = earlier #: Prism::Node?
        while (current = current && @parents[current]) && !current.equal?(node)
          return true if CONDITIONS.include?(current.class)
        end
        false
      end

      # What runs a part of itself by what another part gives.
      CONDITIONS = [Prism::IfNode, Prism::UnlessNode, Prism::AndNode, Prism::OrNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode].freeze #: Array[singleton(Prism::Node)]

      # The loops, blocks, and lambdas around a node.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def bodies(node)
        found = [] #: Array[Prism::Node]
        current = node #: Prism::Node?
        while (current = @parents[current]) && !current.is_a?(Prism::DefNode)
          found << current if [Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::BlockNode, Prism::LambdaNode].include?(current.class)
        end
        found
      end

      #: () -> bool
      def own_raise? = @raises

      # Whether the node may give the read another value: any call but one
      # that changes nothing, since the object may be reached from any.
      # @rbs node: Prism::Node
      # @rbs key: String
      #: (Prism::Node, String) -> bool
      def may_change?(node, key)
        case node
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::CallTargetNode, Prism::CallOperatorWriteNode,
             Prism::CallAndWriteNode, Prism::CallOrWriteNode, Prism::IndexTargetNode, Prism::IndexOperatorWriteNode,
             Prism::IndexAndWriteNode, Prism::IndexOrWriteNode then true
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode then key.split.include?("lvar:#{node.name}") || asks?(node)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode then key.split.include?("ivar:#{node.name}") || asks?(node)
        when Prism::CallNode then !changes_nothing?(node) && !apart?(node, key)
        else asks?(node)
        end
      end

      # Whether Ruby runs a method that the text does not write, on a value
      # that may be an object of the app or of a library: to_s in `"#{one}"`,
      # `===` in `when one`, to_ary in `a, b = one`. A list of a library, such
      # as a relation, may run the app's code once it is read.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def asks?(node)
        case node
        when Prism::EmbeddedStatementsNode, Prism::EmbeddedVariableNode then !plain?(node.is_a?(Prism::EmbeddedStatementsNode) ? node.statements : node.variable) && @defined.include?(:to_s)
        when Prism::MultiWriteNode then !plain?(node.value) && (!node.value.is_a?(Prism::ArrayNode) || [*node.lefts, *node.rights].any?(Prism::MultiTargetNode))
        when Prism::SplatNode then !plain?(node.expression) && !node.expression.nil?
        when Prism::AssocSplatNode then !plain?(node.value) && !node.value.nil?
        when Prism::ForNode then !plain?(node.collection)
        when Prism::WhenNode then !node.conditions.all? { constant?(_1) || plain?(_1) } && gives_any?(%i[=== ==])
        when Prism::CaseMatchNode then gives_any?(%i[=== == deconstruct deconstruct_keys method_missing])
        when Prism::MatchPredicateNode, Prism::MatchRequiredNode then gives_any?(%i[=== == deconstruct deconstruct_keys method_missing])
        when Prism::AssocNode then !plain?(node.key) && gives_any?(%i[hash eql?])
        when Prism::RangeNode, Prism::FlipFlopNode then ![node.left, node.right].compact.all? { plain?(_1) } && gives_any?(%i[<=> == coerce method_missing])
        when Prism::GlobalVariableWriteNode then !plain?(node.value) && gives_any?(CONVERSIONS)
        when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::GlobalVariableOperatorWriteNode
          @defined.include?(node.binary_operator) || (!plain?(node.value) && gives_any?(CONVERSIONS))
        when Prism::ConstantReadNode, Prism::ConstantPathNode then @defined.include?(:const_missing)
        else false
        end
      end

      #: (Prism::Node) -> bool
      def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      #: (Array[Symbol]) -> bool
      def gives_any?(names) = names.any? { @defined.include?(_1) }

      # Whether a value is one of VALUES or a new collection of them, by how
      # it is written. A node of its own answers for what is in it.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> bool
      def plain?(node)
        case node
        when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::ImaginaryNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode,
             Prism::RegularExpressionNode, Prism::XStringNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedRegularExpressionNode, Prism::DefinedNode then true
        when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode then node.compact_child_nodes.all? { plain?(_1) }
        when Prism::StatementsNode then plain?(node.body.last)
        when Prism::ParenthesesNode then plain?(node.body)
        when Prism::RangeNode then [node.left, node.right].compact.all? { plain?(_1) }
        when Prism::CallNode
          reached = calls_at(node).flat_map(&:reached)
          node.block.nil? && !reached.empty? && reached.all? { VALUES.include?(_1.split("#").first.to_s) } && !@defined.include?(node.name)
        else false
        end
      end

      # Whether a method that is handed the arguments may ask one of them
      # something that the app answers.
      # @rbs node: Prism::CallNode
      # @rbs rows: Array[Parameters::Call]
      #: (Prism::CallNode, Array[Parameters::Call]) -> bool
      def asks_given?(node, rows)
        asked = ANSWERED_BY[node.name]
        return true if asked && gives_any?(asked) && !plain?(node.receiver) && (rows.empty? || !rows.all? { of_values?(_1.receiver_type) })

        given = (node.arguments&.arguments || []).reject { constant?(_1) || plain?(_1) }
        return false if given.empty? || !gives_any?(CONVERSIONS)

        rows.empty? || rows.any? { |row| row.spread || [*row.arguments.map(&:last), *row.keywords.values].then { |types| types.empty? || types.any? { !_1.match?(CollectionFlow::HARMLESS) } } }
      end

      # Whether a call writes a variable that the read does not ask.
      # @rbs node: Prism::CallNode
      # @rbs key: String
      #: (Prism::CallNode, String) -> bool
      def apart?(node, key)
        return false if @defined.include?(node.name)

        reached = calls_at(node).flat_map(&:reached)
        !reached.empty? && reached.all? { |method| (reader = ONE_READER[method]) && !key.split.include?("#{reader}(") }
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def changes_nothing?(node)
        return false if node.block.is_a?(Prism::BlockArgumentNode) || @defined.include?(node.name)

        rows = calls_at(node)
        return !asks_given?(node, rows) if ChangedReads::READ_ONLY.include?(node.name)

        reached = rows.flat_map(&:reached)
        # A call that the checker refuses on a value that may be nil reaches
        # nothing: it runs a method of the value, or raises. One that no
        # signature says could get the object only as an argument.
        return !rows.empty? && (node.arguments&.arguments || []).all? { PLAIN.include?(_1.class) } && rows.all? { of_values?(_1.receiver_type) } if reached.empty?

        reached.all? { @pure.include?(_1) || STILL.include?(_1) || VALUES.include?(_1.split("#").first.to_s) } && !asks_given?(node, rows)
      end

      # Whether each member of a type is one of VALUES or nil.
      # @rbs type: String?
      #: (String?) -> bool
      def of_values?(type)
        type.to_s.delete("()").split(" | ").then { |members| !members.empty? && members.all? { _1 == "nil" || VALUES.include?(_1) } }
      end
    end

    # One file's reads of the results that are steady by their bodies.
    class Bodies < Code
      # @rbs @object: String?
      # @rbs @told: bool
      # @rbs @named: NamedWrites
      # @rbs @reads: Set[String]
      # @rbs @locals: Hash[Symbol, Set[String]]

      # @rbs defined: Names
      # @rbs raises: bool
      # @rbs named: NamedWrites
      #: (Names, bool, NamedWrites) -> Array[ChangedReads::Read]
      def unsure(defined, raises, named)
        @defined = defined
        @named = named
        @reads = Set.new
        @raises = raises
        # A test in the body of a class, or in no class, narrows too.
        scopes = [@root, *@parents.keys].grep_v(Prism::StatementsNode).select { SCOPES.include?(_1.class) }
        scopes.flat_map do |scope|
          nodes = body_nodes(scope)
          @locals = NamedWrites.locals(scope, nodes)
          reads_of(nodes)
        end
      end

      private

      # What holds code of its own.
      SCOPES = [Prism::ProgramNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

      # @rbs nodes: Array[Prism::Node]
      #: (Array[Prism::Node]) -> Array[ChangedReads::Read]
      def reads_of(nodes)
        reads = nodes.filter_map { |node| [node, value(node).to_s] if node.is_a?(Prism::CallNode) && pure_owner(node) && value(node) } #: Array[[Prism::CallNode, String]]
        reads.filter_map do |node, key|
          next if !narrowed?(node) || asked?(node)

          # Where the checker says that the receiver has no nil, an earlier
          # read told it so, by whatever form of a test.
          told = receiver_of(node)
          tests = reads.filter_map { |other, same| other if same == key && before?(other, node, node) && (told || test?(other)) }
          @object = value(node.receiver)
          @told = told
          @reads = read_by(node)
          test, change = change_after(nodes, key, tests, node)
          next unless test && change

          location = node.location
          ChangedReads::Read.new(path: @path, line: location.start_line, column: (node.message_loc || location).start_character_column,
                                 owner: pure_owner(node).to_s, name: node.name.to_s, tested: test.location.start_line,
                                 changed: change.location.start_line, change: describe(change))
        end
      end

      # The last test that a change comes after, with the change. A test that
      # every way to the read passes answers for the ones before it.
      # @rbs nodes: Array[Prism::Node]
      # @rbs key: String
      # @rbs tests: Array[Prism::CallNode]
      # @rbs read: Prism::Node
      #: (Array[Prism::Node], String, Array[Prism::CallNode], Prism::Node) -> [Prism::CallNode, Prism::Node]?
      def change_after(nodes, key, tests, read)
        tests.reverse_each do |test|
          change = change_between(nodes, key, test, read)
          return [test, change] if change
          return if test?(test) && arms(test).all? { inside?(read, _1) }
        end
        nil
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def receiver_of(node)
        parent = @parents[node]
        parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !calls_at(parent).empty?
      end

      # Whether the read is part of a test, or what a case asks about.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def test?(node)
        parent = @parents[node]
        tested?(node) || ((parent.is_a?(Prism::CaseNode) || parent.is_a?(Prism::CaseMatchNode)) && parent.predicate.equal?(node))
      end

      # The variables that a read stands on: those of its reader's body, and of
      # each reader on the way to it.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Set[String]
      def read_by(node)
        case node
        when Prism::CallNode then @named.reads(node.name) | read_by(node.receiver)
        when Prism::InstanceVariableReadNode then Set[node.name.to_s]
        else Set.new
        end
      end

      # Whether the node writes what the read stands on, by what the project's
      # own methods show, or hands the object to a method that no text and no
      # signature shows.
      # @rbs node: Prism::Node
      # @rbs key: String
      #: (Prism::Node, String) -> bool
      def may_change?(node, key)
        case node
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then true
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode then key.split.include?("lvar:#{node.name}") || asks?(node)
        when Prism::CallNode then (@told || names?(node)) && (hit?(@named.written(node, @path, @locals)) || unread?(node) || behind?(node) || asks_given?(node, calls_at(node)))
        else hit?(@named.written(node, @path, @locals)) || asks?(node)
        end
      end

      # @rbs written: Set[String]
      #: (Set[String]) -> bool
      def hit?(written) = written.include?(NamedWrites::ANYTHING) || written.intersect?(@reads)

      # Whether a def of the project by one of the names writes what the read
      # stands on.
      #: (Array[Symbol]) -> bool
      def asked_hit?(names) = names.any? { @named.defines?(_1) && hit?(@named.writes(_1)) }

      # Whether the call hands the object of the read to a method that nothing
      # shows.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def unread?(node)
        return false if ChangedReads::READ_ONLY.include?(node.name) || @named.defines?(node.name) || !calls_at(node).flat_map(&:reached).empty?

        (node.arguments&.arguments || []).any? { value(_1) == @object }
      end

      # Whether a library's method that the call reached runs one of the
      # project's: each for map, <=> for `<`, to_proc for `&one`, a method by
      # its name for `&:drop`, and method_missing for a name with no def.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def behind?(node)
        reached = calls_at(node).flat_map(&:reached)
        names = [] #: Array[Symbol]
        names << :each if reached.any? { _1.start_with?("::Enumerable#") }
        names << :<=> if reached.any? { _1.start_with?("::Comparable#") }
        names.concat(OF_ELEMENTS.fetch(node.name, [])) if reached.any? { _1.start_with?("::Array#", "::Hash#", "::Enumerable#") }
        names << :method_missing if (reached.empty? && !@named.defines?(node.name)) || NamedWrites::SENDS.include?(node.name)
        if (block = node.block).is_a?(Prism::BlockArgumentNode)
          given = block.expression
          names << (given.is_a?(Prism::SymbolNode) ? given.unescaped.to_sym : :to_proc)
        end
        asked_hit?(names)
      end

      # What a list asks its elements for, by the list's method.
      OF_ELEMENTS = {
        join: %i[to_s to_str to_ary], inspect: %i[inspect], to_s: %i[inspect], flatten: %i[to_ary], sum: %i[+ coerce],
        sort: %i[<=>], sort_by: %i[<=>], min: %i[<=>], max: %i[<=>], minmax: %i[<=>], uniq: %i[hash eql?], tally: %i[hash eql?], group_by: %i[hash eql?],
        include?: %i[==], index: %i[==], delete: %i[==], count: %i[==], "==": %i[==], "-": %i[hash eql? ==], "&": %i[hash eql? ==], "|": %i[hash eql? ==]
      }.freeze #: Hash[Symbol, Array[Symbol]]

      # What Ruby's own methods ask an argument for, of CONVERSIONS: a name
      # such as call or each is one that the app calls by itself.
      GIVEN = (CONVERSIONS - %i[+ each begin end size write call method_missing respond_to? respond_to_missing?]).freeze #: Array[Symbol]

      # A refusal that a method's own mark takes away is false but where such
      # a call changes the object, and most texts hold one: `check` stays
      # quiet but where the project's def of the asked name writes what the
      # read stands on, as a to_s that clears the note does in `"#{self}"`.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def asks?(node)
        return false unless super

        names, asked = asked_of(node)
        asked_hit?(names) && (@told || asked.any? { value(_1) == @object })
      end

      # The names Ruby asks for at a node, with the values it asks.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> [Array[Symbol], Array[Prism::Node?]]
      def asked_of(node)
        case node
        when Prism::EmbeddedStatementsNode then [%i[to_s], [node.statements&.body&.last]]
        when Prism::EmbeddedVariableNode then [%i[to_s], [node.variable]]
        when Prism::MultiWriteNode then [%i[to_ary], [node.value]]
        when Prism::SplatNode then [%i[to_a], [node.expression]]
        when Prism::AssocSplatNode then [%i[to_hash], [node.value]]
        when Prism::ForNode then [%i[each], [node.collection]]
        when Prism::WhenNode
          parent = @parents[node]
          [%i[=== ==], [*node.conditions, (parent.predicate if parent.is_a?(Prism::CaseNode))]]
        when Prism::CaseMatchNode then [%i[=== == deconstruct deconstruct_keys], [node.predicate]]
        when Prism::MatchPredicateNode, Prism::MatchRequiredNode then [%i[=== == deconstruct deconstruct_keys], [node.value]]
        when Prism::AssocNode then [%i[hash eql?], [node.key]]
        when Prism::RangeNode then [%i[<=>], [node.left, node.right]]
        else [[], []]
        end
      end

      # @rbs node: Prism::Node
      #: (Prism::Node) -> String
      def describe(node)
        name = asked_of(node).first.find { asked_hit?([_1]) }
        name ? "#{name}, which Ruby calls for `#{node.location.slice.lines.first.to_s.strip}`," : super
      end

      # @rbs node: Prism::CallNode
      # @rbs rows: Array[Parameters::Call]
      #: (Prism::CallNode, Array[Parameters::Call]) -> bool
      def asks_given?(node, rows)
        return true if asked_hit?(ANSWERED_BY[node.name] || []) && (@told || value(node.receiver) == @object)
        # What a method of the project asks stands in its own body.
        return false unless !@named.defines?(node.name) && asked_hit?(GIVEN) && super

        (node.arguments&.arguments || []).each_with_index.any? do |argument, at|
          next false if constant?(argument) || plain?(argument)
          # The checker says that the argument is a text or a number.
          next false if !rows.empty? && rows.all? { |row| row.spread.nil? && of_values?(row.arguments[at]&.last) }

          @told || value(argument) == @object
        end
      end

      # Whether the call is on the object of the read or takes it, where only
      # such a call counts.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def names?(node) = value(node.receiver) == @object || (node.arguments&.arguments || []).any? { value(_1) == @object }
    end
  end
end
