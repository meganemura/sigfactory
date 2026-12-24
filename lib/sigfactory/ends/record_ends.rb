# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "../results"
require_relative "../trees"
require_relative "tuple_ends"

module Sigfactory
  # Pure: a Ruby text in, the defs whose every exit is a new hash with the
  # same keys written out, out, and what the checker gave such a def in, its
  # record out. The checker types `{ id: 1, name: "a" }` as
  # `Hash[Symbol, Integer | String]` where nothing asks for a record. That
  # loses which key holds what, and refuses `takes(**row)`, so such a method
  # is untyped without this rule. Declared as `{ id: untyped, name: untyped }`,
  # the method has the checker read each value at its key.
  #
  # The rule is an allowlist.
  # Every value the def ends with or returns is a hash literal written there,
  # with literal symbol keys and nothing else, the same keys at each exit, or
  # is nil, or the exit raises. Such a hash is a new one at each call, so
  # what a caller that nobody reads does with it changes no other caller's.
  #
  # The record stands only while every use of a value of that type is a read
  # it answers rightly (changed?), and the method is untyped again otherwise.
  # The value of a key that can change itself, as a list, is untyped, since
  # `row[:tags] << 1` is no use of the record. A record whose every value is
  # untyped is still one, since it says which keys there are.
  #
  # A call may take the hash where it is made, as in `render json: row`. No
  # name of the caller's holds it then, so what the call does with it makes
  # no type wrong, as long as no other value of the type can be the same
  # hash (Handed). It knows Prism, and RBS for
  # how a key is written, and nothing of Steep or files.
  module RecordEnds
    # A def of the rule: the line it opens on, its name, and the keys each
    # hash has, in order of their names. sure are the keys whose type the
    # checker prints as it is, whatever the values beside them (plain?).
    Found = Data.define(
      :line, #: Integer
      :name, #: String
      :keys, #: Array[Symbol]
      :sure #: Set[Symbol]
    )

    # What a text does with calls of the methods of the rule: where one is an
    # argument itself, by the line and the name of the call that takes it and
    # its place there, and where one is all that is written to a local, by
    # the line and the local's name.
    Handed = Data.define(
      :places, #: Set[[Integer, String, Integer | String]]
      :written #: Set[[Integer, String]]
    )

    # The calls that no hash is handed to: one that runs a method by a name,
    # and one that makes an object, whose members may have the type of what
    # it was made with. A writer, as `[]=`, is none either, since the value
    # of the write is the hash.
    HIDES = %i[send public_send __send__ try try! new].freeze #: Array[Symbol]

    # The reads of one key, which the checkers answer from the record where
    # the key is written as a symbol. An untyped key gets the type of the
    # first one.
    KEYED = %i[[] fetch dig].freeze #: Array[Symbol]

    # The calls on a hash that leave it as it was, give no other name of it,
    # and are answered the same by a record and by Ruby. `to_h`, `merge`,
    # `reject`, and `each` run too, and get a type that is too wide.
    READS = (KEYED + %i[key? has_key? include? member? size length count empty? any? nil? ! is_a? kind_of? instance_of? respond_to? frozen?]).freeze #: Array[Symbol]

    # The type while no key is known, which Results does not write.
    KEYS_LOST = "::Hash[::Symbol, untyped]" #: String

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("def ") && text.include?("{")

      parsed = Trees.of(text)
      return [] unless parsed.success?

      defs = [] #: Array[Prism::DefNode]
      queue = [parsed.value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        defs << node if node.is_a?(Prism::DefNode)
      end
      defs.filter_map { |node| (keys = keys_of(node)) && Found.new(line: node.location.start_line, name: node.name.to_s, keys: keys, sure: sure(node)) }.sort_by(&:line)
    end

    # The keys each hash the def gives has, nil where an exit is none of the
    # rule's.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Symbol]?
    def self.keys_of(node)
      exits = TupleEnds.ends(node.body, Prism::HashNode) + TupleEnds.returned(node.body, Prism::HashNode)
      return nil if exits.include?(:other)

      sets = exits.filter_map { _1.is_a?(Symbol) ? nil : written(_1) }.uniq
      return nil unless sets.size == 1 && exits.none? { !_1.is_a?(Symbol) && written(_1).nil? }

      sets.first
    end

    # The keys whose value is plain at every exit.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Set[Symbol]
    def self.sure(node)
      exits = TupleEnds.ends(node.body, Prism::HashNode) + TupleEnds.returned(node.body, Prism::HashNode)
      kept = exits.filter_map do |pairs|
        next if pairs.is_a?(Symbol)

        pairs.filter_map do |pair|
          key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
          key.is_a?(Prism::SymbolNode) && pair.is_a?(Prism::AssocNode) && plain?(pair.value) ? key.unescaped.to_sym : nil
        end.to_set
      end #: Array[Set[Symbol]]
      kept.reduce { |one, other| one & other } || Set.new
    end

    # Whether the checker prints untyped for the value wherever a part of it
    # is untyped: a literal, a constant, an instance variable, self, or a
    # call with no argument and no block on one of these. It joins the arms
    # of `x ? y : 1` without an untyped one, picks an overload by an untyped
    # argument, and keeps the first type of a local.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.plain?(node)
      case node
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode,
           Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InstanceVariableReadNode, Prism::SelfNode then true
      when Prism::CallNode then node.arguments.nil? && node.block.nil? && (node.receiver.nil? || plain?(node.receiver))
      else false
      end
    end

    # The record of what the checker printed, with untyped at each key that
    # is not sure. nil for any other type.
    # @rbs printed: String
    # @rbs sure: Set[Symbol]
    #: (String, Set[Symbol]) -> String?
    def self.known(printed, sure)
      arms = Results.spelled(printed).map do |arm|
        given = fields(arm)
        return nil unless given || %w[nil bot].include?(arm)

        given ? spelled(given.to_h { |key, type| [key, sure.include?(key) ? type : "untyped"] }) : arm
      end
      Results.union(arms)
    end

    # The keys of a hash literal's pairs, nil where one is not a symbol that
    # RBS can write, or is there twice.
    # @rbs pairs: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Symbol]?
    def self.written(pairs)
      keys = pairs.map do |pair|
        key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
        return nil unless key.is_a?(Prism::SymbolNode)

        key.unescaped.to_sym
      end
      keys.empty? || keys.uniq.size < keys.size || keys.any? { !key?(_1) } ? nil : keys.sort
    end

    # Whether RBS reads the key back as it is. One line it cannot read takes
    # the whole signature file away.
    # @rbs key: Symbol
    #: (Symbol) -> bool
    def self.key?(key)
      back = RBS::Parser.parse_type(spelled({ key => "untyped" }), require_eof: true)
      back.is_a?(RBS::Types::Record) && back.fields.keys == [key] && fields(spelled({ key => "untyped" })) == { key => "untyped" }
    rescue RBS::ParsingError
      false
    end

    # The names that a text calls twice or more in one def, or outside of
    # one, and calls something on there. The checker forgets what a test said of a method's value before
    # the next call of it: `row[:name].upcase if row[:name]` is refused
    # where the name can be nil.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.repeated(text)
      counts = Hash.new(0) #: Hash[[Integer, String], Integer]
      asked = Set.new #: Set[[Integer, String]]
      queue = [[Trees.of(text).value, 0]] #: Array[[Prism::Node, Integer]]
      while (node, scope = queue.shift)
        inner = node.is_a?(Prism::DefNode) ? node.location.start_offset + 1 : scope
        if node.is_a?(Prism::CallNode)
          counts[[scope, node.name.to_s]] += 1
          receiver = node.receiver
          asked << [scope, receiver.name.to_s] if receiver.is_a?(Prism::CallNode)
        end
        queue.concat(node.compact_child_nodes.map { [_1, inner] })
      end
      counts.select { |pair, count| count > 1 && asked.include?(pair) }.to_set { |pair, _| pair[1] }
    end

    # The names of the methods that a text writes as a symbol or a string, or
    # hands on as `memoize def row`: code that takes the name may wrap the
    # method in one that keeps the hash.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.named(text)
      found = Set.new #: Set[String]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        case node
        when Prism::SymbolNode, Prism::StringNode then found << node.unescaped
        when Prism::CallNode
          given = node.arguments&.arguments || []
          given.each { found << _1.name.to_s if _1.is_a?(Prism::DefNode) } unless VISIBILITY.include?(node.name)
        end
      end
      found
    end

    # The calls that take a def for its name and wrap nothing.
    VISIBILITY = %i[private public protected module_function private_class_method public_class_method].freeze #: Array[Symbol]

    # The names a text calls.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.called(text)
      found = Set.new #: Set[String]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        found << node.name.to_s if node.is_a?(Prism::CallNode)
      end
      found
    end

    # The names of the methods a text defines with a parameter.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.defined(text)
      found = Set.new #: Set[String]
      queue = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        found << node.name.to_s if node.is_a?(Prism::DefNode) && node.parameters
      end
      found
    end

    # Where a text hands on or writes a call of one of the names (Handed).
    # @rbs text: String
    # @rbs names: Set[String]
    #: (String, Set[String]) -> Handed
    def self.handed(text, names)
      good = Set.new #: Set[[Integer, String, Integer | String]]
      bad = Set.new #: Set[[Integer, String, Integer | String]]
      written = Set.new #: Set[[Integer, String]]
      other = Set.new #: Set[[Integer, String]]
      direct = ->(node) { node.is_a?(Prism::CallNode) && names.include?(node.name.to_s) }
      queue = names.empty? ? [] : [Trees.of(text).value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode
          (direct.call(node.value) ? written : other) << [node.location.start_line, node.name.to_s]
        when Prism::CallNode
          name = node.name.to_s
          takes = !HIDES.include?(node.name) && !name.end_with?("=")
          (node.arguments&.arguments || []).each_with_index do |given, index|
            pairs = given.is_a?(Prism::KeywordHashNode) ? given.elements.grep(Prism::AssocNode) : [] #: Array[Prism::AssocNode]
            rows = pairs.filter_map { |pair| (key = pair.key).is_a?(Prism::SymbolNode) ? [key.unescaped, pair.value] : nil } #: Array[[Integer | String, Prism::Node]]
            rows << [index, given] if pairs.empty?
            rows.each { |place, value| (takes && direct.call(value) ? good : bad) << [node.location.start_line, name, place] }
          end
        end
      end
      Handed.new(places: good - bad, written: written - other)
    end

    # Whether every other value of the record's type is a new hash too, so
    # that none can be one a call was handed: each local is written with a
    # call of a method of the rule, and no other method gives the type.
    # @rbs record: String
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs results: Array[Results::Result]
    # @rbs keyed: Hash[[String, Integer, String], Array[Symbol]]
    # @rbs handed: Hash[String, Handed]
    #: (String, Array[Reassigned::LocalWrite], Array[Results::Result], Hash[[String, Integer, String], Array[Symbol]], Hash[String, Handed]) -> bool
    def self.fresh?(record, writes, results, keyed, handed)
      arms = Results.spelled(record) - ["nil"]
      held = ->(type) { arms.any? { type.to_s.include?(_1) } }
      writes.none? { held.call(_1.type) && !handed[_1.path]&.written&.include?([_1.line, _1.name]) } &&
        results.none? { |row| [row.body, *row.returns].any? { held.call(_1) } && !keyed.key?([row.path, row.line, row.name]) }
    end

    # Whether each value of the type is a record, or nil.
    # @rbs type: String
    #: (String) -> bool
    def self.record?(type) = (Results.spelled(type) - ["nil"]).then { |arms| arms.any? && arms.all? { _1.start_with?("{") } }

    # What the method is declared as while the checker reads the values.
    # @rbs keys: Array[Symbol]
    #: (Array[Symbol]) -> String
    def self.asked(keys) = "#{spelled(keys.to_h { [_1, "untyped"] })} | nil"

    # The record as the checkers print it, with the keys by name, so that a
    # value of the type is found by its text.
    # @rbs fields: Hash[Symbol, String]
    #: (Hash[Symbol, String]) -> String
    def self.spelled(fields)
      "{ #{fields.sort_by { |key, _| key.to_s }.map { |key, type| "#{key.inspect} => #{type}" }.join(", ")} }"
    end

    # The one record that holds each value, key by key, with nil beside it
    # where a value is nil. A key is untyped where a value has no type there,
    # or one whose object may change (still?), or can be nil in a method that
    # is called again after a test (twice). nil where a value is anything
    # else, or where the record itself can be nil in such a method.
    # @rbs values: Array[String]
    # @rbs keys: Array[Symbol]
    # @rbs twice: bool
    #: (Array[String], Array[Symbol], bool) -> String?
    def self.joined(values, keys, twice)
      every = values.reject { _1 == "bot" }.flat_map { Results.spelled(_1) }.uniq
      return nil if twice && every.include?("nil")

      rows = (every - ["nil"]).map { fields(_1) }
      return nil if rows.empty? || rows.any? { _1.nil? || _1.keys.sort != keys }

      types = keys.to_h do |key|
        type = Results.union(rows.compact.map { _1.fetch(key) })
        [key, still?(type) && !(twice && Results.spelled(type).include?("nil")) ? type : "untyped"]
      end
      every.include?("nil") ? "#{spelled(types)} | nil" : spelled(types)
    end

    # Whether every arm is a class with no arguments of its own, a class
    # object, nil, or a boolean. The elements of a list and the values of a
    # hash are what a change of one makes wrong.
    # @rbs type: String
    #: (String) -> bool
    def self.still?(type)
      return false if Results.unwritten(type)

      Results.spelled(type).all? { |arm| %w[nil bool true false].include?(arm) || arm.match?(/\A(?:singleton\()?::[A-Z][\w:]*\)?\z/) }
    end

    # The types of a record's keys, nil for any other type.
    # @rbs type: String
    #: (String) -> Hash[Symbol, String]?
    def self.fields(type)
      return nil unless type.start_with?("{")

      read = RBS::Parser.parse_type(type, require_eof: true)
      return nil unless read.is_a?(RBS::Types::Record) && read.optional_fields.empty?

      found = {} #: Hash[Symbol, String]
      read.fields.each do |key, given|
        return nil unless key.is_a?(Symbol)

        found[key] = given.to_s
      end
      found
    rescue RBS::ParsingError
      nil
    end

    # Whether some use of the record is one that may change it or that the
    # checker answers with a type too wide. The hash is new at each call of
    # the method, so only what is done to a value of this type counts. A
    # record in another type, as in a list of them, counts as the record.
    # handed has the places where a call may take the hash, by path. A
    # method that the code defines may give its parameter the type of what it
    # is handed and keep the hash under another name, so a call of one of own
    # takes none: each name the code defines, with the owners it is defined
    # on as the checkers name them, for a call that surely reaches another.
    # @rbs record: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs kept: Array[Results::Assignment]
    # @rbs handed: Hash[String, Handed]
    # @rbs own: Hash[String, Array[String]]
    #: (String, Array[Parameters::Call], Array[Results::Assignment], ?Hash[String, Handed], ?Hash[String, Array[String]]) -> bool
    def self.changed?(record, calls, kept, handed = {}, own = {})
      arms = Results.spelled(record) - ["nil"]
      keys = arms.flat_map { fields(_1)&.keys || [] }.map(&:inspect)
      held = ->(type) { arms.any? { type.to_s.include?(_1) } }
      return true if kept.any? { held.call(_1.type) }

      calls.any? do |call|
        places = call.arguments.each_with_index.filter_map { |(_, type), index| index if held.call(type) } + call.keywords.filter_map { |key, type| key if held.call(type) } #: Array[Integer | String]
        next true if places.any? { |place| !handed[call.path]&.places&.include?([call.line, call.name, place]) }
        next true if places.any? && (mine = own[call.name]) && (call.reached.empty? || call.reached.intersect?(mine))
        next false unless held.call(call.receiver_type)
        next true if !READS.include?(call.name.to_sym) || call.spread
        next false unless KEYED.include?(call.name.to_sym)

        kind, type = call.arguments.first
        kind != "sym" || !keys.include?(type.to_s) || (call.name == "dig" && call.arguments.size > 1)
      end
    end

    # Whether the record says of its values what the hash type the checker
    # gave before says of them together (TupleEnds.same?), where that type
    # knows them all.
    # @rbs record: String
    # @rbs hash: String
    #: (String, String) -> bool
    def self.same?(record, hash)
      known = Results.arms(hash).flat_map { _1.start_with?("::Hash[") ? Results.arms_of_arguments(_1).drop(1) : [] }.flat_map { Results.spelled(_1) }
      return true if known.empty? || known.include?("untyped")

      given = Results.spelled(record).flat_map { fields(_1)&.values || [] }.flat_map { Results.spelled(_1) }
      given.all? { _1 == "untyped" || known.include?(_1) || (_1 == "bool" && known.intersect?(%w[true false])) }
    end

    # The type with each record in it as RBS writes one: `{ id: ::Integer }`
    # where the checkers print `{ :id => ::Integer }`.
    # @rbs type: String
    #: (String) -> String
    def self.as_rbs(type)
      type.include?("=>") ? RBS::Parser.parse_type(type, require_eof: true).to_s : type
    end
  end
end
