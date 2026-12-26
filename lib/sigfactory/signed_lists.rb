# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "doubts/collection_flow"
require_relative "held_lines"
require_relative "parameters"
require_relative "doubts/places"
require_relative "doubts/shared_collections"
require_relative "trees"

module Sigfactory
  # Holds the defs that read a collection by a method whose type a person
  # wrote (`def items: () -> Array[Integer]`) where other code may change what
  # it holds. The checker takes the written type at each read, and a signature
  # stays as its author wrote it, so a list that `o.items << "x"` changes
  # would give `o.items.last` a type that does not hold in every other def.
  #
  # A method of a library whose signature gives a collection is asked the same
  # where a checked text calls it, unless it is known to make a new one each
  # time (NEW), since an exception hands out one backtrace to all who ask.
  #
  # The question is asked of the name, as SharedCollections asks it of a
  # constant: each read of it, in any text, goes only to a listed call, or no
  # def that reads it keeps a type. The names that give the same collection,
  # as the variable that the method returns, are asked with it.
  #
  # It is pure: texts and what the checker said in, the defs and lines out.
  # It knows Prism, and nothing of files or Rails.
  class SignedLists
    # @rbs @nested: Hash[Symbol, bool]
    # @rbs @owners: Set[String]
    # @rbs @checked: Hash[String, String]
    # @rbs @others: Hash[String, String]
    # @rbs @signed: Hash[Symbol, bool]
    # @rbs @shared: [Hash[Symbol, bool], Set[String]]
    # @rbs @held: HeldLines?
    # @rbs @reads: Hash[Symbol, Array[Read]]
    # @rbs @spelled: Hash[Symbol, Array[Read]]
    # @rbs @defs: Hash[Symbol, Array[Read]]
    # @rbs @links: Array[[Symbol, Symbol]]
    # @rbs @made: Set[Symbol]
    # @rbs @computed: Array[String]

    # One place that names a method or an instance variable, with the nodes
    # from it outward and whether the check reads its text.
    Read = Data.define(
      :path, #: String
      :checked, #: bool
      :node, #: Prism::Node
      :above #: Hash[Prism::Node, Prism::Node]
    )
    class Read
      #: () -> Integer
      def line = node.location.start_line
    end

    # The calls that make a collection of their own, whoever holds the one
    # they are made on.
    FRESH = %i[map collect flat_map collect_concat filter_map select filter reject sort sort_by group_by partition uniq keys values split lines chars
               + - & |].freeze #: Array[Symbol]

    # The calls that read the elements of what they are given into a
    # collection of their own, or only compare it.
    JOINS = %i[+ - & | == != concat include? zip].freeze #: Array[Symbol]

    # The calls that give an element, which may be a collection itself.
    ELEMENTS = %i[[] at dig fetch first last min max find detect values_at].freeze #: Array[Symbol]

    # The methods of Ruby's own that make the collection they give at each
    # call, or whose own collection CollectionFlow follows. Any other method of
    # a library may give the one it holds, as Exception#backtrace,
    # Method#source_location, and Gem.path do.
    NEW = /\A::(?:
      (?:Array|Hash|Set|String|Symbol|Integer|Float|Numeric|Rational|Complex|Range|Regexp|MatchData|Struct|Enumerable|Enumerator(?:::\w+)*|Comparable
        |Dir|File|File::Stat|IO|Pathname|Module|Class|Kernel|Process|Signal|Method|UnboundMethod|Proc|GC|ObjectSpace|Encoding|Thread|RBS::Unnamed::ENVClass)
        [\#.](?!source_location\z)
      |(?:CGI|JSON|Shellwords|Open3|URI|YAML|Psych)\.
      |CSV\.(?:parse|parse_line|read|readlines)\z
    )/x #: Regexp

    # The macros whose symbols name a method and read none.
    NAMING = %i[private public protected module_function private_class_method public_class_method attr attr_reader attr_accessor attr_writer].freeze #: Array[Symbol]

    # signed are the methods whose written type gives a collection, by name,
    # each with whether that one may hold another; owners has them in full,
    # as the checker names what a call reached.
    # shared are the same two for the libraries.
    # @rbs checked: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs signed: Hash[Symbol, bool]
    # @rbs owners: Set[String]
    # @rbs shared: [Hash[Symbol, bool], Set[String]]
    #: (Hash[String, String], Hash[String, String], Hash[Symbol, bool], Set[String], ?shared: [Hash[Symbol, bool], Set[String]]) -> void
    def initialize(checked, others, signed, owners, shared: [{}, Set.new])
      @checked = checked
      @others = others
      @signed = signed
      @shared = shared
      @nested = signed
      @owners = owners
      @reads = {}
      @spelled = {}
      @defs = {}
      @links = []
      @made = Set.new
      @computed = []
      @held = nil
    end

    # The defs that read such a collection, each with the reason, and the
    # lines around the reads.
    # @rbs calls: Array[Parameters::Call]
    # @rbs stores: Set[[String, Integer, String]] -- the calls whose every store the checker accepted
    #: (Array[Parameters::Call], Set[[String, Integer, String]]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def affected(calls, stores)
      reasons = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      names, full = @shared
      met = calls.flat_map(&:reached).uniq.select { full.include?(_1) && !_1.match?(NEW) } #: Array[String]
      @owners |= met
      found = met.map { _1[/[^#.]+\z/].to_s.to_sym }.to_h { [_1, names.fetch(_1)] } #: Hash[Symbol, bool]
      @nested = found.merge(@signed) { |_, one, other| one || other }
      return [reasons, lines] if @nested.empty?

      held = read_texts

      rows = calls.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      @nested.each_key do |name|
        next if fresh?(name)

        change = change(name, rows, stores) or next
        [*@reads.fetch(name, []), *@spelled.fetch(name, [])].each do |read|
          next unless read.checked && ours?(read, rows)

          held.hold(read.path, read.line, lines).each { reasons[[read.path, _1]] ||= "#{change} may change the collection that `#{name}` gives" }
        end
      end
      [reasons, lines]
    end

    # Report computed sends and the places where this collection can
    # escape. Following every other name from there would blame unrelated
    # uses of common names such as all, build and fetch.
    #: (Array[Parameters::Call], Set[[String, Integer, String]], Array[String]) -> Hash[String, Array[String]]
    def changes(calls, stores, reasons)
      rows = calls.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      found = {} #: Hash[String, Array[String]]
      reasons.uniq.each do |reason|
        word = reason[/ may change the collection that `([^`]+)` gives\z/, 1]
        next unless word && @nested.key?(word.to_sym)

        places = @computed.dup
        name = word.to_sym
        @spelled.fetch(name, []).each { |site| places << "#{site.path}:#{site.line}" }
        passed = [] #: Array[String]
        @reads.fetch(name, []).each do |read|
          next unless ours?(read, rows)

          links = goes(read, read.node, stores, @nested.fetch(name), Set.new)
          if links.nil?
            places << "#{read.path}:#{read.line}"
          elsif !links.empty?
            passed << "#{read.path}:#{read.line} passes the collection that `#{word}` gives on to #{links.uniq.join(", ")}"
          end
        end
        answers = places.uniq.map { |place| "#{place} may change the collection that `#{word}` gives" }
        found[reason] = answers + passed.uniq if answers.include?(reason)
      end
      found
    end

    private

    # Reads the texts once, and only where a method is asked about.
    #: () -> HeldLines
    def read_texts
      @held ||= begin
        roots = @checked.transform_values { Trees.parse(_1).value } #: Hash[String, Prism::Node]
        roots.each { |path, root| scan(path, root, true) }
        @others.except(*@checked.keys).each { |path, text| scan(path, Trees.parse(text).value, false) }
        HeldLines.new(roots)
      end
    end

    # The place that may change what a method gives, nil where none may.
    #: (Symbol, Hash[[String, Integer, String], Array[Parameters::Call]], Set[[String, Integer, String]]) -> String?
    def change(name, rows, stores)
      return @computed.first unless @computed.empty?

      names = [name] #: Array[Symbol]
      nested = @nested.fetch(name)
      names.each do |each|
        spelled = @spelled.fetch(each, []).first
        return "#{spelled.path}:#{spelled.line}" if spelled

        found = @links.flat_map { |a, b| a == each ? [b] : (b == each ? [a] : []) } #: Array[Symbol]
        @reads.fetch(each, []).each do |read|
          next unless ours?(read, rows)

          met = goes(read, read.node, stores, nested, Set.new) or return "#{read.path}:#{read.line}"
          found.concat(met)
        end
        @defs.fetch(each, []).each do |read|
          inner = [read.node] #: Array[Prism::Node]
          inner.each do |node|
            inner.concat(node.compact_child_nodes)
            from = source(node) or next
            # What an element of another holds is asked of that one as of a
            # collection that holds others.
            nested ||= node.is_a?(Prism::CallNode) && ELEMENTS.include?(node.name)
            met = goes(read.with(node:), node, stores, nested, Set.new)
            found << from if met.nil? || met.include?(each)
          end
        end
        names.concat(found - names)
      end
      nil
    end

    # The name a node's collection has: an instance variable, a method of any
    # object, or the one that an element is taken from.
    #: (Prism::Node?) -> Symbol?
    def source(node)
      case node
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode then node.name
      when Prism::CallNode
        return source(node.receiver) if ELEMENTS.include?(node.name)

        node.name unless node.name == :new || CollectionFlow::PLACE_READS.include?(node.name) || CollectionFlow::GIVES_BACK.include?(node.name) || FRESH.include?(node.name)
      end
    end

    # Whether a read may be one of a method whose type a person wrote, or of
    # one of a name that gives the same: any but a call that the checker saw
    # reach other methods alone.
    #: (Read, Hash[[String, Integer, String], Array[Parameters::Call]]) -> bool
    def ours?(read, rows)
      node = read.node
      return true unless read.checked && node.is_a?(Prism::CallNode) && @nested.key?(node.name)

      found = rows.fetch([read.path, read.line, node.name.to_s], [])
      found.empty? || found.any? { |row| row.kind != "typed" || row.reached.empty? || row.reached.any? { @owners.include?(_1) } }
    end

    # Whether every def of a name makes the collection it gives.
    #: (Symbol) -> bool
    def fresh?(name)
      found = @defs.fetch(name, [])
      return false if found.empty? || @nested.fetch(name) || @made.include?(name)

      found.all? do |read|
        node = read.node
        next false unless node.is_a?(Prism::DefNode) && !node.breadth_first_search { _1.is_a?(Prism::ReturnNode) }

        last = node.body.is_a?(Prism::StatementsNode) ? node.body.body.last : nil
        last.is_a?(Prism::ArrayNode) || last.is_a?(Prism::HashNode) || (last.is_a?(Prism::CallNode) && FRESH.include?(last.name) && !@defs.key?(last.name))
      end
    end

    # The other names that a value gets, nil where it goes to something that
    # may change it.
    # @rbs read: Read
    # @rbs node: Prism::Node
    # @rbs stores: Set[[String, Integer, String]]
    # @rbs nested: bool
    # @rbs seen: Set[Prism::Node]
    #: (Read, Prism::Node, Set[[String, Integer, String]], bool, Set[Prism::Node]) -> Array[Symbol]?
    def goes(read, node, stores, nested, seen)
      met = [] #: Array[Symbol]
      while (above = read.above[node])
        case above
        when Prism::StatementsNode
          return met unless above.body.last.equal?(node)
        when Prism::ProgramNode, Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode, Prism::EmbeddedStatementsNode, Prism::DefinedNode
          return met
        when Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::OrNode, Prism::RescueModifierNode
          # The value goes on to what is around it.
        when Prism::IfNode, Prism::UnlessNode
          return met if above.predicate.equal?(node)
        when Prism::AndNode
          return met if above.left.equal?(node)
        when Prism::DefNode then return met << above.name
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode then met << above.name
        when Prism::LocalVariableWriteNode
          return unless seen.add?(above)

          around = above #: Prism::Node
          around = read.above.fetch(around) while read.above.key?(around) && !around.is_a?(Prism::DefNode)
          inner = [around] #: Array[Prism::Node]
          inner.each do |one|
            inner.concat(one.compact_child_nodes)
            next unless one.is_a?(Prism::LocalVariableReadNode) && one.name == above.name

            next if seen.include?(one)

            found = goes(read, one, stores, nested, seen << one)
            return unless found

            met.concat(found)
          end
        when Prism::MultiWriteNode, Prism::SplatNode
          return nested ? nil : met
        when Prism::ArgumentsNode
          call = read.above[above]
          return if nested || !call.is_a?(Prism::CallNode) || !JOINS.include?(call.name) || @defs.key?(call.name)

          return met
        when Prism::CallNode
          return unless above.receiver.equal?(node)
          return Places::COUNTS.include?(above.name) ? met : nil if nested

          back = SharedCollections::WHOLE.include?(above.name) || CollectionFlow::PLACE_BACK.include?(above.name)
          if stores.include?([read.path, above.location.start_line, above.name.to_s]) then back = true
          elsif !SharedCollections::REMOVES.include?(above.name) && !CollectionFlow::PLACE_READS.include?(above.name) then return
          end
          return met unless back
        else
          return
        end
        node = above
      end
      met
    end

    # @rbs path: String
    # @rbs root: Prism::Node
    # @rbs checked: bool
    #: (String, Prism::Node, bool) -> void
    def scan(path, root, checked)
      above = {} #: Hash[Prism::Node, Prism::Node]
      above.compare_by_identity
      nodes = [root] #: Array[Prism::Node]
      nodes.each do |node|
        node.compact_child_nodes.each do |inner|
          above[inner] = node
          nodes << inner
        end
        read = Read.new(path:, checked:, node:, above:)
        case node
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode then (@reads[node.name] ||= []) << read
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then (@spelled[node.read_name] ||= []) << read
        when Prism::DefNode then (@defs[node.name] ||= []) << read
        when Prism::AliasMethodNode
          made = CollectionFlow.literal_name(node.new_name)
          from = CollectionFlow.literal_name(node.old_name)
          if made && from then @links << [made, from]
          else @computed << "#{path}:#{read.line}"
          end
          @made << made if made
        when Prism::CallNode
          (@reads[node.name] ||= []) << read
          first = CollectionFlow.literal_name(node.arguments&.arguments&.first)
          # A call may name any method where its text does not say which.
          @computed << "#{path}:#{read.line}" if (CollectionFlow::SENDS + SharedCollections::METHODS).include?(node.name) && first.nil?
          if Assigned::Code::READERS.include?(node.name)
            (node.arguments&.arguments || []).each do |given|
              name = CollectionFlow.literal_name(given) or next
              @links << [name, :"@#{name}"]
              @made << name
            end
          end
        when Prism::SymbolNode, Prism::StringNode
          name = CollectionFlow.literal_name(node)
          (@spelled[name] ||= []) << read if name && calls?(node, above)
        end
      end
    end

    # Whether a symbol or a string may be the name of a method to call: a
    # symbol anywhere but after `private` and its like or as the key of what a
    # call is given, and a string that a send or its like is given.
    #: (Prism::SymbolNode | Prism::StringNode, Hash[Prism::Node, Prism::Node]) -> bool
    def calls?(node, above)
      return true if node.unescaped.to_s.start_with?("@")

      outer = above[node]
      call = outer.is_a?(Prism::ArgumentsNode) ? above[outer] : nil
      return false if outer.is_a?(Prism::AliasMethodNode)
      return call.is_a?(Prism::CallNode) && (CollectionFlow::SENDS + SharedCollections::METHODS + [:alias_method, *CollectionFlow::DELEGATORS]).include?(call.name) if node.is_a?(Prism::StringNode)
      return false if call.is_a?(Prism::CallNode) && NAMING.include?(call.name)

      !(outer.is_a?(Prism::AssocNode) && outer.key.equal?(node) && !above[outer].is_a?(Prism::HashPatternNode))
    end
  end
end
