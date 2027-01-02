# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "places"
require_relative "../results"
require_relative "widened"
require_relative "../trees"
require "set"

module Sigfactory
  # A container type at construction is not evidence for its contents
  # after mutation. Keep aliases of local and memoized literals together.
  class CollectionFlow
    # @rbs @alike: Hash[[String, Integer, String], Integer]
    # @rbs @apiece: Set[Prism::Node]
    # @rbs @unsure: Set[Prism::Node]
    # @rbs @code: Assigned::Code
    # @rbs @literal: Set[Prism::Node]
    # @rbs @keys: Set[[String, Integer, String, String]]
    # @rbs @hashes: Set[[String, Integer, String, Integer]]
    # @rbs @named: Set[String]
    # @rbs @typed: Typed
    # @rbs @beside: Hash[String, String]
    # @rbs @beside_definitions: Array[Redefined::Definition]?
    # @rbs @replaced: Hash[Symbol, bool]
    # @rbs @flat_reads: Hash[Array[untyped], bool]
    # @rbs @apart: Hash[[String, Integer, String], Prism::Node]
    # @rbs @clear: Set[[[String, Integer, String], Integer | String]]
    # @rbs @carried: Set[[[String, Integer, String], Integer | String]]
    # @rbs @spread: Set[[String, Integer, String]]
    # @rbs @nameless: Set[Prism::Node]
    # @rbs @held: Set[[String, Integer, String]]
    # @rbs @fresh: Hash[[String, Integer, String], Prism::Node]
    # @rbs @shared: Set[[String, Integer, String]]
    # @rbs @doubtful: Hash[[String, Integer], Widened::Held]

    MUTATORS = %i[push << append prepend unshift insert concat replace []= fill map! collect! flatten!
                  store merge! update transform_values! transform_keys! default= default_proc=].freeze #: Array[Symbol]

    # The calls that hand out the receiver's methods or the receiver as
    # self, to be called later or with a body the text does not show.
    REFLECTS = %i[method public_method singleton_method define_singleton_method instance_eval instance_exec
                  instance_variable_get extend singleton_class].freeze #: Array[Symbol]

    # The calls that read or write a variable of self by its name.
    BY_NAME = %i[instance_variable_get instance_variable_set].freeze #: Array[Symbol]

    # The calls that read or write the locals of the frame they run in,
    # through a binding or a string.
    FRAMES = %i[binding eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # The calls that run a text.
    TEXT_RUNS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # The methods of Array and Hash, and of every object, that can give
    # back their receiver itself, as `to_h` on a Hash or `itself` does,
    # beside those that end in `!` or take a block.
    SELF_RETURNING = %i[itself then yield_self tap to_h to_hash to_a to_ary freeze compare_by_identity rehash replace update concat
                        push append << prepend unshift insert fill keep_if delete_if each each_pair each_key each_value
                        each_with_index each_entry each_slice each_cons reverse_each cycle each_index combination permutation
                        repeated_combination repeated_permutation product].freeze #: Array[Symbol]

    # A send by a literal name is the call it names; one by any other name
    # may be any mutator, so it changes its receiver too.
    SENDS = ClosedWorld::SENDS #: Array[Symbol]

    # The mutators that store what they are given, and nothing a block or
    # the elements make.
    STORES = %i[<< push append prepend unshift insert concat replace []= store merge! update fill add add?].freeze #: Array[Symbol]

    # The mutators that store what their block gives. The checker lets an
    # untyped value into the element type, and says nothing of the block.
    MAKES = %i[fill map! collect! transform_values! transform_keys! merge! update].freeze #: Array[Symbol]

    # The calls whose result the checker types as the receiver, though it
    # holds what the call is given too, also where it refuses that.
    TAKES = %i[| + ^ union merge replace transform_keys! tally].freeze #: Array[Symbol]
    TAKERS = /\A::Set\[/ #: Regexp

    # What the checker says of the collections the texts make with a call:
    # locals has the place of each write of a local whose value it typed as
    # one, and variables that of each such write of an instance variable.
    # stores has the calls by line whose every store it accepted, and
    # refused the other stores in what it typed as a collection. handed has
    # the calls that are given a tuple or a record, which they may change, but
    # for a new hash that nothing else holds.
    # places has where the checker typed a variable as one of those: a write
    # of a local by its column, one of an instance variable by its name, and
    # a call by its name, whose receiver is one. nested has the same of a
    # collection that holds others, or that may. loose has the calls that may
    # change a receiver whose type the checker does not know: such a one may
    # be a collection that another of them holds. drops has the calls of an
    # iterator of Ruby's own, which hands on nothing its block ends with.
    # sets has the writes of a Set, whose `merge` changes it as a Hash's does not.
    # flat has the places whose value holds no collection (FLAT), and the calls
    # on an object that is none (ONE), and full the places and calls of which
    # the checker once said another type: a write by its line and its column or
    # name, and a call by its line, its name, and which of its values. rows has
    # how many calls of a name the checker said something of on a line.
    Typed = Data.define(
      :locals, #: Set[[String, Integer, Integer]]
      :variables, #: Set[[String, Integer, String]]
      :stores, #: Set[[String, Integer, String]]
      :refused, #: Set[[String, Integer, String]]
      :handed, #: Set[[String, Integer, String]]
      :places, #: Set[[String, Integer, Integer | String]]
      :nested, #: Set[[String, Integer, Integer | String]]
      :loose, #: Set[[String, Integer, String]]
      :drops, #: Set[[String, Integer, String]]
      :sets, #: Set[[String, Integer, Integer | String]]
      :flat, #: Set[Array[untyped]]
      :full, #: Set[Array[untyped]]
      :rows #: Hash[[String, Integer, String], Integer]
    )
    class Typed
      # The same with what another check said beside it. A store stands only
      # as the last check accepted it, and an iterator takes no notice of its
      # block only where the last check knew whose it is: the rounds start with
      # no call, so what every check said of one would be nothing.
      # @rbs other: Typed
      #: (Typed) -> Typed
      def with_more(other)
        Typed.new(locals: locals | other.locals, variables: variables | other.variables, stores: other.stores, refused: refused | other.refused,
                  handed: handed | other.handed, places: places | other.places, nested: nested | other.nested, loose: loose | other.loose, drops: other.drops,
                  sets: sets | other.sets, flat: other.flat - full, full: full | other.full, rows: other.rows)
      end

      # Whether a call may put a value of another type in the collection it
      # is made on, or in one it is given.
      # @rbs call: Parameters::Call
      #: (Parameters::Call) -> bool
      def changes?(call)
        at = [call.path, call.line, call.name] #: [String, Integer, String]
        refused.include?(at) || handed.include?(at) || (MUTATORS.include?(call.name.to_sym) && !stores.include?(at))
      end
    end
    UNTYPED = Typed.new(locals: Set.new, variables: Set.new, stores: Set.new, refused: Set.new, handed: Set.new, places: Set.new, nested: Set.new, loose: Set.new, drops: Set.new,
                        sets: Set.new, flat: Set.new, full: Set.new, rows: {}) #: Typed

    # The type of a value that is no collection and holds none: Ruby's own
    # classes of one value, and Active Support's of a time.
    FLAT = /\A[?(]*(?:::(?:String|Symbol|Integer|Float|Rational|Complex|BigDecimal|Regexp|Date|Time|DateTime|NilClass|TrueClass|FalseClass|ActiveSupport::(?:TimeWithZone|Duration|SafeBuffer))|nil|true|false|bool|-?\d+|:\w+[?!]?)[?)]*\z/ #: Regexp

    # The parameters of a request. Their type says nothing of what they hold, so
    # no change inside them makes it wrong, and a collection that is put into
    # them counts as one that other code may change where it is put.
    PARAMETERS = /\A[?(]*::(?:ActionController::Parameters|Sigfactory::RouteParameters::\w+)[?)]*\z/ #: Regexp

    # Kernel's methods with the name of a class.
    CONVERSIONS = %i[Array Hash String Integer Float Rational Complex].freeze #: Array[Symbol]

    # The type of a query of Active Record. It loads records of its model and
    # takes no other value, so it stands with the records.
    QUERY = /\A::(?:[\w:]+::ActiveRecord_\w+|ActiveRecord::(?:Relation|AssociationRelation|Associations::CollectionProxy))\z/ #: Regexp

    # The calls on a query that may give the very list of its records.
    LOADED = %i[records target load_target].freeze #: Array[Symbol]

    # The iterators whose block is handed an element alone, with its place.
    SINGLY = %i[each each_with_index each_entry reverse_each map collect flat_map filter_map select filter reject find detect find_index partition
                group_by sort_by min_by max_by sum any? all? none? one? count to_h index_by].freeze #: Array[Symbol]

    # The name of a class or a module, alone.
    NAMED = /\A[(]*(::[A-Z]\w*(?:::[A-Z]\w*)*)[?)]*\z/ #: Regexp

    # The classes whose name says nothing of whether a value is a collection.
    ANY = %w[::Object ::BasicObject ::Array ::Hash ::Set].freeze #: Array[String]

    # The type of a value whose parts the checker knows: a class with type
    # arguments, a tuple, as `Array(1)` and `divmod` give, or a record. The
    # class is not named, since one of a library is filled as an array is.
    # A range does not change, and a relation takes records of its model alone.
    COLLECTION = /(?<=\w)(?<!::Relation|::Range)\[(?!untyped(?:, untyped)*\])|(?<!\w)(?:\[(?!\])|\{)/ #: Regexp

    # The classes of one value, which are never below an Array, a Hash, or a
    # Set, though a union of one with a list has methods of both.
    ONE = /\A::(?:String|Symbol|Integer|Float|Rational|Complex|BigDecimal|Regexp|Date|Time|DateTime|NilClass|TrueClass|FalseClass|ActiveSupport::(?:TimeWithZone|Duration|SafeBuffer))\z/ #: Regexp

    # The type of a tuple or a record, alone or in a union. The checker
    # gives each place of one a type of its own, and keeps it there whatever
    # moves or takes away an element.
    PLACES = /(?:\A|\(|\| )[\[{]/ #: Regexp

    # The type of a collection that holds another.
    NESTED = /\[.*(?:#{COLLECTION})/ #: Regexp

    # The calls that leave each element of a tuple or a record in its place.
    # A call with another name counts as a change, and so does one of these
    # with an untyped argument, for which the checker takes the first place.
    # tap and then are not here, since they hand the value on, and reject is
    # not, since RBS says of it, as of delete_if, that it gives the receiver.
    PLACE_READS = %i[[] at dig fetch first last values_at slice slice_when take take_while drop drop_while size length count empty? any? all? none? one?
                     each each_with_index each_with_object each_pair each_key each_value each_entry each_slice each_cons each_index reverse_each
                     map collect flat_map collect_concat filter_map select filter find detect find_index index rindex partition group_by sort_by
                     min max minmax min_by max_by sum sort reverse rotate inject reduce zip product compact uniq flatten transpose join pack
                     to_a to_ary to_h to_hash to_set to_s inspect entries include? member? key? has_key? value? has_value? key keys values except merge
                     invert transform_values transform_keys tally cycle + - & | * <=> == != === =~ ! eql? equal? hash
                     is_a? kind_of? instance_of? nil? respond_to? class dup clone itself freeze frozen? present? blank? presence].freeze #: Array[Symbol]

    # The reads that may give back the receiver itself.
    PLACE_BACK = (PLACE_READS & SELF_RETURNING | %i[presence]).freeze #: Array[Symbol]

    # Every call that may give back the receiver itself, the ones that change
    # it among them, but `tap` and its like, whose block is a change already.
    GIVES_BACK = (SELF_RETURNING | %i[presence clear sort! sort_by! shuffle! reverse! rotate! map! collect! select! filter! reject! uniq! compact! flatten!
                                      merge! transform_values! transform_keys! delete_if keep_if add add?]).freeze #: Array[Symbol]

    # The iterators of Ruby's own classes that take no notice of what their
    # block ends with, and the types whose they are. An Enumerator's is not
    # here: `xs.map.each { … }` hands the value on to `map`.
    DROPS = %i[each each_with_index each_with_object each_pair each_key each_value each_entry each_slice each_cons each_index reverse_each cycle
               each_char each_byte each_line times upto downto step].freeze #: Array[Symbol]
    DROPPERS = /\A(?:\[(?!\])|::(?:Array|Hash|Set|Range)\[|::(?:Integer|String)\z)/ #: Regexp

    # The ones of them that Enumerable runs on the receiver's `each`, which
    # gets what their block ends with. The `each` of a subclass may keep it,
    # and the checker may know an object of one as an Array alone.
    BY_EACH = %i[each_with_index each_with_object each_entry each_slice each_cons reverse_each cycle].freeze #: Array[Symbol]

    # The comparisons that ask the other value, where it answers to_ary or
    # to_hash, and so hand it the receiver.
    ASKING = %i[== != === eql? <=>].freeze #: Array[Symbol]

    # The reads of a hash that ask a value only about the keys.
    KEYED = %i[[] dig fetch key? has_key? include? member? values_at slice except].freeze #: Array[Symbol]

    # A hash none of whose keys is a collection.
    FLAT_KEYS = /\A::Hash\[(?:(?:::[A-Z]\w*)+|[^,:\[{(]+),/ #: Regexp

    # A type of which every class it names is one of Ruby's own whose
    # comparison changes nothing: any other may be handed what it is compared
    # with. A literal has the type the method asks for (`::int`, `_Key`).
    HARMLESS = /\A(?:[\s\[\]{}()|&?,]|=>|"(?:[^"\\]|\\.)*"|-?\d+|:(?!:)(?:"(?:[^"\\]|\\.)*"|\w+[?!]?)|\w+[?!]?:(?!:)|(?:nil|true|false|bool)\b|
                ::(?:Array|Hash|Set|String|Symbol|Integer|Float|Rational|Complex|Range|Regexp|NilClass|TrueClass|FalseClass|Date|Time|DateTime)\b(?!::)|
                ::(?:int|real|string|interned|boolish|boolean|range|_ToInt|_ToStr|Hash::_Key)\b(?!::))*\z/x #: Regexp

    # Whether a call that leaves its receiver as it is may hand it, or a
    # collection it holds, to one of the values it is given: `==` hands the
    # receiver to an object that answers to_ary, and `include?`, `any?`, `|`,
    # and more hand each element to the value's own `==`, `===`, or `eql?`.
    # @rbs name: Symbol
    # @rbs receiver: String
    # @rbs given: Array[String]
    #: (Symbol, String, Array[String]) -> bool
    def self.asks?(name, receiver, given)
      return false unless receiver.match?(COLLECTION) && (ASKING.include?(name) || receiver.match?(NESTED))
      return false if given.all? { _1.match?(HARMLESS) }

      !(KEYED.include?(name) && receiver.match?(FLAT_KEYS))
    end

    # COLLECTION, with the classes that a call on one shows to be below an
    # Array, a Hash, or a Set: `class Ids < ::Array[::Integer]` in a signature
    # gives its elements a type that its own name does not say. A call
    # on a union says so of each class in it but the ones of one value, since
    # `(::Ids | ::Array[::Tag])#last` reaches the method of Array for both.
    # A record of a model is below none of them.
    # @rbs calls: Array[Parameters::Call]
    # @rbs records: ^(String) -> bool -- whether a name is a model's
    #: (Array[Parameters::Call], ?^(String) -> bool) -> Regexp
    def self.holding(calls, records = ->(_) { false })
      below = calls.flat_map do |row|
        next [] unless row.reached.any? { _1.match?(/\A::(?:Array|Hash|Set)#/) }

        # In a union the methods reached do not say whose each is.
        Results.arms(row.receiver_type.to_s).grep(/\A::[A-Z][\w:]*\z/).reject { _1.match?(Widened::FIXED) || _1.match?(ONE) || records.call(_1) }
      end.uniq #: Array[String]
      below.empty? ? COLLECTION : /#{COLLECTION}|(?<![\w:])(?:#{Regexp.union(below.sort)})(?![\w:\[])/
    end

    # Whether a store may also put nil in a list whose type holds none:
    # `rows[3] = row` fills the places before it in a shorter list. The
    # signature of Ruby does not say so, and the checker accepts the store.
    # @rbs row: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.pads?(row)
      held = row.receiver_type.to_s[/\A::Array\[(.*)\]\z/m, 1]
      row.name == "[]=" && !held.nil? && !Results.arms(held).any? { _1 == "nil" || _1.end_with?("?") }
    end

    # A store of an untyped value may store anything, and one in a union
    # says nothing of the one collection that it reaches.
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs calls: Array[Parameters::Call]
    # @rbs modules: ^(String) -> bool -- whether a name is a module's, whose methods a collection may have
    # @rbs records: ^(String) -> bool -- whether a name is a model's whose records hold no collection with a type
    #: (Array[Reassigned::LocalWrite], Array[Results::Assignment], Array[Parameters::Call], ?^(String) -> bool, ?^(String) -> bool) ?{ (Parameters::Call, Integer | String, String) -> bool } -> Typed
    def self.typed(writes, assignments, calls, modules = ->(_) { true }, records = ->(_) { false }, &made)
      collection = holding(calls, records)
      stored = calls.select { STORES.include?(_1.name.to_sym) }.group_by { [_1.path, _1.line, _1.name] }
      accepted = Set.new #: Set[[String, Integer, String]]
      refused = Set.new #: Set[[String, Integer, String]]
      stored.each_value do |rows|
        sure = rows.all? do |row|
          given = [row.receiver_type.to_s, *row.arguments.map(&:last), *row.keywords.values]
          row.kind == "typed" && row.spread.nil? && row.receiver_type.to_s.match?(/\A::(?:Array|Hash|Set)\[/) && given.none? { _1.include?("untyped") } && !pads?(row)
        end
        if sure then accepted.merge(rows.map { [_1.path, _1.line, _1.name] })
        elsif rows.any? { _1.receiver_type.to_s.match?(collection) } then refused.merge(rows.map { [_1.path, _1.line, _1.name] })
        end
      end
      handed = Set.new #: Set[[String, Integer, String]]
      places = Set.new #: Set[[String, Integer, Integer | String]]
      loose = Set.new #: Set[[String, Integer, String]]
      calls.each do |row|
        given = [*row.arguments.map(&:last), *row.keywords.values]
        asks = !STORES.include?(row.name.to_sym) && asks?(row.name.to_sym, row.receiver_type.to_s, given)
        read = PLACE_READS.include?(row.name.to_sym) && !asks
        places << [row.path, row.line, row.name] if row.receiver_type.to_s.match?(PLACES)
        takes = TAKES.include?(row.name.to_sym) && (row.receiver_type.to_s.match?(TAKERS) || %w[transform_keys! tally].include?(row.name)) && (row.kind != "typed" || !row.spread.nil? || given.any? { _1.include?("untyped") })
        refused << [row.path, row.line, row.name] if asks || takes || (row.receiver_type.to_s.match?(PLACES) && (!read || given.include?("untyped")))
        loose << [row.path, row.line, row.name] if (row.kind != "typed" || row.receiver_type.to_s.include?("untyped")) && (!PLACE_READS.include?(row.name.to_sym) || given.any? { !_1.match?(HARMLESS) })
        passed = [*row.arguments.each_with_index.map { |(_, type), index| [index, type] }, *row.keywords.to_a] #: Array[[Integer | String, String]]
        handed << [row.path, row.line, row.name] if !read && passed.any? { |place, type| type.match?(PLACES) && !made&.call(row, place, type) }
      end
      # No call says what `set |= given` is given, so each such write counts,
      # under its operator.
      [*writes, *assignments].each { |row| TAKES.first(3).each { |name| refused << [row.path, row.line, "#{name}="] } if row.type.to_s.match?(TAKERS) }
      drops = Set.new #: Set[[String, Integer, String]]
      other = Set.new #: Set[[String, Integer, String]]
      calls.each do |row|
        next unless DROPS.include?(row.name.to_sym)

        (row.kind == "typed" && row.receiver_type.to_s.match?(DROPPERS) ? drops : other) << [row.path, row.line, row.name]
      end
      writes.each { places << [_1.path, _1.line, _1.column] if _1.type.match?(PLACES) }
      assignments.each { places << [_1.path, _1.line, _1.name] if _1.type.to_s.match?(PLACES) }
      nested = Set.new #: Set[[String, Integer, Integer | String]]
      writes.each { nested << [_1.path, _1.line, _1.column] if _1.type.match?(NESTED) }
      assignments.each { nested << [_1.path, _1.line, _1.name] if _1.type.to_s.match?(NESTED) }
      # What the checker says of a tuple in a chain it refuses may be the type
      # of an element of it.
      calls.each { nested << [_1.path, _1.line, _1.name] if _1.receiver_type.to_s.match?(NESTED) || (_1.kind != "typed" && _1.receiver_type.to_s.match?(PLACES)) }
      sets = Set.new #: Set[[String, Integer, Integer | String]]
      writes.each { sets << [_1.path, _1.line, _1.column] if _1.type.match?(TAKERS) }
      assignments.each { sets << [_1.path, _1.line, _1.name] if _1.type.to_s.match?(TAKERS) }
      rows = Hash.new(0) #: Hash[[String, Integer, String], Integer]
      calls.each { rows[[_1.path, _1.line, _1.name]] += 1 }
      Typed.new(locals: writes.select { _1.type.match?(collection) }.to_set { [_1.path, _1.line, _1.column] },
                variables: assignments.select { _1.type.to_s.match?(collection) }.to_set { [_1.path, _1.line, _1.name] }, stores: accepted, refused:, handed:, places:, nested:, loose:, drops: drops - other,
                sets:, rows:, **flat(writes, assignments, calls, collection, modules, records))
    end

    # Whether an arm of a type is of no collection and holds none: one value
    # (FLAT), a record, or a query for records.
    # @rbs arm: String
    # @rbs records: ^(String) -> bool
    #: (String, ^(String) -> bool) -> bool
    def self.single?(arm, records)
      return true if arm.match?(FLAT) || arm.match?(PARAMETERS)

      names = arm.delete("()?").split(" & ").flat_map { |part| part.match?(/\A::[\w:]+(?:\[::[\w:]+\])?\z/) ? part.delete("]").split("[") : [""] }
      names.all? do |name|
        name.match?(QUERY) ? records.call(name[/\A(.+)::ActiveRecord_\w+\z/, 1] || "::ActiveRecord::Relation") : records.call(name.sub(/::_[A-Z]\w*\z/, ""))
      end
    end

    # The places whose value holds no collection, by what the checker said of
    # each, and the ones of which it said something else. It says nothing by
    # `untyped`: a round that gives a method no type yet, or a note, does.
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs calls: Array[Parameters::Call]
    # @rbs collection: Regexp
    # @rbs modules: ^(String) -> bool
    # @rbs records: ^(String) -> bool
    #: (Array[Reassigned::LocalWrite], Array[Results::Assignment], Array[Parameters::Call], Regexp, ^(String) -> bool, ^(String) -> bool) -> { flat: Set[Array[untyped]], full: Set[Array[untyped]] }
    def self.flat(writes, assignments, calls, collection, modules, records)
      found = Hash.new { |hash, place| hash[place] = [] } #: Hash[Array[untyped], Array[bool?]]
      kinds = {} #: Hash[String, bool?]
      says = ->(type) { kinds.fetch(type) { kinds[type] = type.include?("untyped") ? nil : Results.arms(type).all? { single?(_1, records) } } } #: ^(String) -> bool?
      ones = {} #: Hash[String, bool?]
      one = lambda do |type|
        ones.fetch(type) do
          ones[type] = type.include?("untyped") ? nil : Results.arms(type).all? do |arm|
            single?(arm, records) || ((name = arm[NAMED, 1]) && !ANY.include?(name) && !arm.match?(collection) && !modules.call(name))
          end
        end
      end #: ^(String) -> bool?
      # What a target of `a, b = value` takes from the value. No type stands on
      # a part of an untyped one.
      parts = lambda do |type|
        Results.arms(type).all? { |arm| arm == "untyped" || arm.match?(FLAT) || ((each = arm[/\A::Array\[(.*)\]\z/, 1]) && (each == "untyped" || says.(each))) }
      end #: ^(String) -> bool
      writes.each { found[[_1.path, _1.line, _1.column]] << says.(_1.type) }
      assignments.each { found[[_1.path, _1.line, _1.name]] << says.(_1.type.to_s) }
      calls.each do |row|
        at = [row.path, row.line, row.name] #: Array[untyped]
        on = row.receiver_type || "untyped"
        found[[*at, :on]] << says.(on)
        found[[*at, :value]] << (says.(on) && Results.arms(on).all? { _1.match?(FLAT) })
        found[[*at, :gives]] << ((result = row.gives) && says.(result))
        found[[*at, :parts]] << ((given = row.gives) && parts.(given))
        found[[*at, :each]] << (SINGLY.include?(row.name.to_sym) && (elements = on[/\A::(?:Array|Set|Enumerator)\[(.*)\]\z/, 1]) ? says.(elements) : says.(on))
        found[[*at, :one]] << (row.kind == "typed" && !row.reached.empty? ? one.(on) : false)
        next found[[*at, :spread]] << false unless row.spread.nil?

        row.arguments.each_with_index { |(_, type), index| found[[*at, index]] << says.(type) }
        row.keywords.each { |key, type| found[[*at, key]] << says.(type) }
      end
      flat = found.select { |place, all| all.all? && !found.key?([*place.first(3), :spread]) }
      { flat: flat.keys.to_set, full: found.select { |_, all| all.include?(false) }.keys.to_set }
    end

    # The calls that run their block on another object, or as a method of one.
    MOVES = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec define_method define_singleton_method lambda proc].freeze #: Array[Symbol]

    # The instance variables that a block names which may run on any object: a
    # variable of each class may be the one it changes.
    #: (Hash[String, String]) -> Set[String]
    def self.moved(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        pending = [[Trees.of(text).value, false]] #: Array[[Prism::Node, bool]]
        pending.each do |node, inside|
          case node
          when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            found << node.name.to_s if inside
          when Prism::CallNode
            block = node.block
            runs = MOVES.include?(node.name) || (node.name == :new && node.receiver&.slice&.delete_prefix("::") == "Proc")
            pending << [block, true] if block && runs
          when Prism::LambdaNode then inside = true
          end
          node.compact_child_nodes.each { pending << [_1, inside] }
        end
      end
      found
    end

    # Whether a def on this receiver is one of a class's or a module's own
    # object, and of no instance: `def self.x` or `def Order.x`.
    #: (Prism::Node) -> bool
    def self.own?(receiver)
      receiver.is_a?(Prism::SelfNode) || receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
    end

    # The defs that Assigned::Code does not list, by the class or module their
    # text stands in and whether they are methods of its own object: a def with
    # a receiver or in `class << self`, one in a block or under a condition, one
    # that a later def of the name replaces, and one at the top of a text.
    # @rbs texts: Hash[String, String]
    # @rbs listed: Array[Assigned::Def]
    #: (Hash[String, String], Array[Assigned::Def]) -> Hash[[String, bool], Array[Assigned::Def]]
    def self.unlisted(texts, listed)
      known = listed.to_set { [_1.path, _1.node.location.start_offset] } #: Set[[String, Integer]]
      found = {} #: Hash[[String, bool], Array[Assigned::Def]]
      texts.each do |path, text|
        pending = [[Trees.of(text).value, "", false]] #: Array[[Prism::Node, String, bool]]
        pending.each do |node, owner, own_object|
          case node
          when Prism::ClassNode, Prism::ModuleNode then owner, own_object = "#{owner}::#{node.constant_path.slice}", false
          when Prism::SingletonClassNode then own_object = own?(node.expression)
          when Prism::DefNode
            unless known.include?([path, node.location.start_offset])
              (found[[owner, node.receiver.nil? ? own_object : own?(node.receiver)]] ||= []) << Assigned::Def.new(node:, path:, visibility: :public)
            end
          end
          node.compact_child_nodes.each { pending << [_1, owner, own_object] }
        end
      end
      found
    end

    attr_reader :defs #: Set[[String, Integer]]
    attr_reader :lines #: Set[[String, Integer]]
    # Each def that reads a changed collection, by its first line, which a
    # note of its collections' types may let go (Widened).
    attr_reader :doubtful #: Hash[[String, Integer], Widened::Held]

    # The holds without the defs the block names: their lines and their
    # results.
    #: () { ([String, Integer]) -> bool } -> [Set[[String, Integer]], Set[[String, Integer]]]
    def without(&)
      gone, kept = @doubtful.values.partition { yield [_1.entry.path, _1.entry.node.location.start_line] }
      lines = @lines - gone.flat_map { |row| lines_of(row) } | kept.flat_map { |row| lines_of(row) }
      [@defs.reject { yield _1 }.to_set, lines]
    end

    # Whether the write of an instance variable on a line of a held def
    # stores a value the def's collections cannot reach (apart?). A line
    # that also holds another write of the variable keeps its hold.
    #: (String, Integer, String) -> bool
    def apart?(path, line, name) = @apart.key?([path, line, name]) && !@held.include?([path, line, name])

    # A call on a line of a held def, with the type of each argument that the
    # def's collections cannot reach given back from the call as the checker
    # read it.
    # @rbs held: Parameters::Call
    # @rbs read: Parameters::Call
    #: (Parameters::Call, Parameters::Call) -> Parameters::Call
    def clear_arguments(held, read)
      place = [read.path, read.line, read.name] #: [String, Integer, String]
      return held if @spread.include?(place)

      held.with(
        arguments: held.arguments.zip(read.arguments).each_with_index.map { |(kept, given), at| given && clear?([place, at]) ? given : kept },
        keywords: held.keywords.to_h { |key, type| [key, clear?([place, key]) ? read.keywords.fetch(key) : type] }
      )
    end

    #: ([[String, Integer, String], Integer | String]) -> bool
    def clear?(place) = @clear.include?(place) && !@carried.include?(place)

    # Whether the write of an instance variable on a line of a held def
    # stores a new literal (fresh_value?). What the checker says of one comes
    # from no collection of the def, so the write keeps its type where that
    # names no elements. A line that also holds another write of the variable
    # keeps its hold.
    #: (String, Integer, String) -> bool
    def fresh?(path, line, name) = @fresh.key?([path, line, name]) && !@shared.include?([path, line, name])

    # In exposed, every instance variable: a read by a name the text does
    # not give.
    ANY_VARIABLE = "@*" #: String

    # The calls that run a block or a string with their receiver as self.
    EVALS = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec].freeze #: Array[Symbol]

    # The calls that make a method from a block.
    DEFINES = %i[define_method define_singleton_method].freeze #: Array[Symbol]

    # The calls that make a method public or protected by its name.
    VISIBILITY = %i[public protected public_class_method public_constant module_function].freeze #: Array[Symbol]

    # In named, every method: a send or a method object by a name the
    # text does not give.
    ANY_NAME = "*" #: String

    # The name a symbol or string literal gives, nil for any other node.
    # A string of bytes that are not valid in its encoding, such as a
    # file's magic number, names no method, and String#to_sym raises on it.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.literal_name(node)
      return unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

      text = node.unescaped
      text.to_sym if text.valid_encoding?
    end

    # The method names the texts give as a literal symbol or string, or as
    # the old name of an alias, with ANY_NAME for a send or a method object
    # by a name they do not give: a private method that one of them names
    # may be called from anywhere, as `q.send(:table)` or a public alias.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[String]
    def self.named(texts)
      found = Set.new #: Set[String]
      texts.each do |text|
        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::SymbolNode, Prism::StringNode then found << node.unescaped
          when Prism::AliasMethodNode
            old = node.old_name
            found << ANY_NAME unless old.is_a?(Prism::SymbolNode) && (name = literal_name(old)) && !(DEFINES + EVALS + SENDS + VISIBILITY).include?(name)
          when Prism::CallNode
            # A block or a string run with another object as self calls
            # its private methods, and a visibility call by names the text
            # does not give may make any of them public.
            arguments = node.arguments&.arguments || []
            called = node.name
            # A send by a literal name is the call it names.
            if SENDS.include?(called) && (sent = literal_name(arguments.first))
              called = sent
              arguments = arguments.drop(1)
            end
            if EVALS.include?(called) && (node.block || !arguments.empty?)
              found << ANY_NAME
              next
            end
            # A module made from a block can be mixed into any object, so
            # a def in it calls private methods the text does not name.
            if called == :new && node.block && %w[Module Class ::Module ::Class].include?(node.receiver&.slice.to_s)
              found << ANY_NAME
              next
            end
            # An alias of a definer or an eval is one under another name.
            if called == :alias_method
              old = arguments[1]
              literal = literal_name(old)
              found << ANY_NAME if literal.nil? || (DEFINES + EVALS + SENDS + VISIBILITY).include?(literal)
            end
            # A method made from a block runs it with the object as self,
            # so its body calls private methods the text does not name.
            if DEFINES.include?(called) && (node.block || arguments.length > 1)
              found << ANY_NAME
              next
            end
            if VISIBILITY.include?(called)
              found << ANY_NAME unless arguments.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::DefNode) }
              next
            end
            next unless SENDS.include?(node.name) || REFLECTS.first(3).include?(node.name) || %i[instance_method public_instance_method].include?(node.name)

            first = arguments.first
            found << ANY_NAME unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          end
        end
      end
      texts.each { |text| module_calls(Trees.of(text).value, false, found) }
      found
    end

    # Adds the names a def of a module, or code outside every class, calls
    # with no receiver: a module can be mixed into any object, and code at
    # the top runs on main, whose private methods every object answers, so
    # such a call can reach a private method of any class.
    # @rbs node: Prism::Node
    # @rbs in_class: bool
    # @rbs found: Set[String]
    #: (Prism::Node, bool, Set[String]) -> void
    def self.module_calls(node, in_class, found)
      inner = case node
              when Prism::ClassNode then true
              when Prism::ModuleNode then false
              else in_class
              end
      found << node.name.to_s if node.is_a?(Prism::CallNode) && node.receiver.nil? && !in_class
      node.compact_child_nodes.each { module_calls(_1, inner, found) }
    end

    # The calls on a hash that return an element, a count, a truth, or a
    # new collection, and never the hash itself or a change of it.
    HASH_READS = %i[[] fetch key? has_key? include? member? size length count empty? any? none? dig values_at keys values].freeze #: Array[Symbol]

    # Forwardable's definers, which read their accessor by its name.
    DELEGATORS = %i[def_delegator def_delegators def_instance_delegator def_instance_delegators delegate instance_delegate
                    def_single_delegator def_single_delegators single_delegate].to_set.freeze #: Set[Symbol]

    # The names that reach an instance variable by reflection or run code
    # the text does not show: a call of one, a symbol of one (a method
    # object, a send), or a send by a name the text does not give.
    REFLECTION = %i[instance_variable_get instance_variable_set instance_variables remove_instance_variable binding
                    eval instance_eval instance_exec class_eval class_exec module_eval module_exec].freeze #: Array[Symbol]

    # The instance variables that hold a hash literal and that the texts
    # touch only in the shapes listed here, so no code can change or
    # hand out the hash: every write is a hash literal of literal keys and
    # values, and every read is the receiver of one of HASH_READS. A text
    # that names a REFLECTION or sends a name it does not give leaves no
    # variable listed. Every other variable that holds a hash literal is
    # taken as changed, whatever the scan finds.
    # @rbs texts: Array[String]
    #: (Array[String]) -> [Set[String], Set[String]]
    def self.held_hashes(texts)
      holding = Set.new #: Set[String]
      bad = Set.new #: Set[String]
      loud = false
      scalar = [Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode]
      literal = lambda do |value|
        value.is_a?(Prism::HashNode) && value.elements.all? do |pair|
          pair.is_a?(Prism::AssocNode) && scalar.any? { pair.key.is_a?(_1) } && scalar.any? { pair.value.is_a?(_1) }
        end
      end
      texts.each do |text|
        result = Trees.of(text)
        next loud = true unless result.success?

        stack = [[result.value, nil]] #: Array[[Prism::Node, Prism::Node?]]
        while (pair = stack.pop)
          node, parent = pair
          case node
          when Prism::InstanceVariableWriteNode
            name = node.name.to_s
            holding << name if node.value.is_a?(Prism::HashNode) && !node.value.elements.empty?
            bad << name unless literal.(node.value)
          when Prism::InstanceVariableReadNode
            bad << node.name.to_s unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && HASH_READS.include?(parent.name)
          when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
            bad << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode
            loud ||= REFLECTION.include?(literal_name(node))
            # A name of a variable as a value hands the variable to code
            # that reads it by that name, as Forwardable's
            # `def_delegator :@h, :store` does, with no read in the text.
            bad << node.unescaped if node.unescaped.start_with?("@")
          when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
            first = node.parts.first
            loud ||= first.is_a?(Prism::StringNode) && first.unescaped.start_with?("@")
          when Prism::CallNode
            # A delegator whose accessor the text does not spell may name
            # any variable.
            if DELEGATORS.include?(node.name)
              accessor = node.arguments&.arguments&.first
              named = ->(arg) { arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode) } #: ^(Prism::Node?) -> bool
              loud ||= if accessor.is_a?(Prism::KeywordHashNode) || accessor.is_a?(Prism::HashNode)
                         !accessor.elements.all? { _1.is_a?(Prism::AssocNode) && named.(_1.value) }
                       else
                         !named.(accessor)
                       end
            end
            loud ||= REFLECTION.include?(node.name)
            if SENDS.include?(node.name)
              first = node.arguments&.arguments&.first
              loud ||= !(first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
            end
          end
          node.compact_child_nodes.each { stack << [_1, node] }
        end
      end
      held = loud ? Set.new : holding - bad #: Set[String]
      [held, holding - held]
    end

    # In exposed, the variables of every owner.
    ANY_OWNER = "*" #: String

    # The instance variables the texts read by name from outside the
    # object's own methods' text, as `instance_variable_get(:@x)`, with
    # ANY_VARIABLE for a name the text does not give. Code outside the
    # texts reading a variable by reflection is outside what sigfactory
    # sees, as a write by reflection there is. A text that is run, as
    # `instance_eval("@x")`, reads the variables it spells.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[String]
    def self.reflected(texts)
      found = Set.new #: Set[String]
      texts.each do |text|
        next unless text.include?("instance_variable_get") || text.match?(/send\b|__send__|\bmethod\b|eval\b/)

        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
            found << ANY_VARIABLE if node.unescaped == "instance_variable_get" || TEXT_RUNS.include?(node.unescaped.to_sym)
            next
          end
          next unless node.is_a?(Prism::CallNode)

          found.merge(spelled_in(node)) if TEXT_RUNS.include?(node.name) && node.arguments
          # A send by a name the text does not give may be
          # instance_variable_get, and one by a literal name is a mention of
          # that name, read above.
          if SENDS.include?(node.name)
            found << ANY_VARIABLE if hands_name?(node.arguments&.arguments || [])
            next
          end
          next unless node.name == :instance_variable_get

          first = node.arguments&.arguments&.first
          found << (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : ANY_VARIABLE)
        end
      end
      found
    end

    # Whether a send by a name the text does not give may read a variable by
    # name. instance_variable_get, and each call that runs a text, asks for an
    # argument, so `send(name)` alone is none of them: Ruby raises there.
    #: (Array[Prism::Node]) -> bool
    def self.hands_name?(given)
      name = given.first
      return false if name.nil? || name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

      given.size > 1 || name.is_a?(Prism::SplatNode) || name.is_a?(Prism::ForwardingArgumentsNode)
    end

    # The variables that the text a call runs may read. A class_eval mostly
    # defines methods, and one that only fills in their names reads the
    # variables it spells.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Set[String]
    def self.spelled_in(call)
      given = call.arguments&.arguments&.first
      parts = given.is_a?(Prism::InterpolatedStringNode) ? given.parts : [given]
      texts = parts.map { |part| part.is_a?(Prism::StringNode) ? part.unescaped : nil }
      names = texts.compact.flat_map { _1.scan(/@\w+/).flatten.compact }.to_set
      defines = %i[class_eval module_eval].include?(call.name) && texts.any?
      cut = texts.each_cons(2).any? { |text, after| after.nil? && text&.match?(/@\w*\z/) }
      texts.include?(nil) && (!defines || cut) ? names << ANY_VARIABLE : names
    end

    # exposed holds, by owner, the instance variables an attribute reader
    # hands out or the texts read by reflection (ANY_OWNER for every
    # owner): code outside the texts may change the collection one holds.
    # @rbs code: Assigned::Code
    # @rbs exposed: Hash[String, Set[String]]
    # @rbs related: Hash[String, Array[String]]
    # @rbs named: Set[String]
    # @rbs unheld: Set[String]
    # @rbs texts: Hash[String, String] -- the texts of code, for the defs it does not list
    # @rbs beside: Hash[String, String] -- the texts of Ruby that the check leaves out
    # @rbs typed: Typed
    #: (Assigned::Code, ?Hash[String, Set[String]], ?Hash[String, Array[String]], ?Set[String], ?Set[String], ?texts: Hash[String, String], ?beside: Hash[String, String], ?typed: Typed) -> void
    def initialize(code, exposed = {}, related = {}, named = Set.new, unheld = Set.new, texts: {}, beside: {}, typed: UNTYPED)
      @code = code
      @typed = typed
      @beside = beside
      @replaced = {}
      @flat_reads = {}
      listed = [*code.classes.values, *code.modules.values].flat_map { _1.defs.values } #: Array[Assigned::Def]
      others = CollectionFlow.unlisted(texts, listed)
      written = [*listed, *others.values.flatten]
      @alike = alike(written)
      @unsure = unsure(written)
      @apiece = apiece(written)
      @named = named
      @defs = Set.new
      @lines = Set.new
      @apart = {} #: Hash[[String, Integer, String], Prism::Node]
      @clear = Set.new #: Set[[[String, Integer, String], Integer | String]]
      @carried = Set.new #: Set[[[String, Integer, String], Integer | String]]
      @spread = Set.new #: Set[[String, Integer, String]]
      # The calls that change a collection no name holds, as `[1].push(x)`
      # does: what such a call gives carries the change.
      @nameless = Set.new.compare_by_identity #: Set[Prism::Node]
      @held = Set.new #: Set[[String, Integer, String]]
      @fresh = {} #: Hash[[String, Integer, String], Prism::Node]
      @shared = Set.new #: Set[[String, Integer, String]]
      @doubtful = {}
      @literal = Set.new #: Set[Prism::Node]
      @keys = Set.new #: Set[[String, Integer, String, String]]
      @hashes = Set.new #: Set[[String, Integer, String, Integer]]
      # The instances of a class run the methods of the classes it is
      # related to, and of any module, so a variable one of those changes
      # or hands out is changed in the class too: a first scan finds them,
      # and a second takes them in.
      everywhere = exposed.fetch(ANY_OWNER, Set.new) | unheld | CollectionFlow.moved(texts)
      own = code.classes.to_h { |name, body| [name, exposed.fetch(name, Set.new)] }
      rescan = Set.new #: Set[String]
      first = code.classes.to_h do |name, body|
        found = scan(body.defs.values, own.fetch(name) | everywhere) { rescan << name }
        [name, found]
      end
      mixed = code.modules.each_value.map { scan(_1.defs.values, everywhere) }.reduce(Set.new, :|) #: Set[String]
      # Who else writes a variable that one of the other defs reads is not
      # known here, so any list a variable of theirs holds counts as changed.
      others.each do |(_, own_object), defs|
        found = scan(defs, everywhere | [ANY_VARIABLE])
        mixed |= found - [ANY_VARIABLE] unless own_object
      end
      code.classes.each do |name, body|
        next unless rescan.include?(name)

        family = related.fetch(name, []).flat_map { first.fetch(_1, Set.new).to_a + own.fetch(_1, Set.new).to_a }
        scan(body.defs.values, own.fetch(name) | everywhere | mixed | family.to_set)
      end
    end

    # @rbs methods: Array[Assigned::Def]
    # @rbs exposed: Set[String]
    #: (Array[Assigned::Def], ?Set[String]) ?{ () -> void } -> Set[String]
    def scan(methods, exposed = Set.new)
      edges = [] #: Array[[String, String]]
      arrays = Set.new #: Set[String]
      changed = Set.new #: Set[String]
      literal = Set.new #: Set[String]
      stored = [] #: Array[String]
      uses = {} #: Hash[Assigned::Def, Set[String]]
      # What says nothing of which name changes, or changes what a method of
      # the object itself answers.
      open = Set.new #: Set[Assigned::Def]
      own = Set.new #: Set[String]
      params = methods.to_h { [_1.node.name, _1.node.parameters] }
      exposing = Set.new #: Set[String]
      # A literal handed straight to a parameter through a call has
      # no local write to mark the parameter as a collection. Only the
      # parameter needs this mark: each fresh result is independent.
      returning = Set.new #: Set[String]
      into_parameters = [] #: Array[[String, String]]
      flat = flat_literals(methods)
      gone, holding = let_go(methods)
      [arrays, changed].each { _1.merge(gone) }
      loose = [] #: Array[[Assigned::Def, String]]
      sets = Set.new #: Set[String]
      merged = [] #: Array[String]
      plain = Set.new.compare_by_identity #: Set[Prism::Node]
      methods.each do |entry|
        fn = entry.node
        nodes = [fn] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        literals(fn)
        hashes(entry.path, nodes)
        reads = Set.new #: Set[String]
        uses[entry] = reads
        nodes.each do |node|
          ref = reference(fn.name, node)
          reads << ref if ref
          case node
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
            to = node.is_a?(Prism::LocalVariableWriteNode) ? "#{fn.name}:#{node.name}" : node.name.to_s
            reads << to
            edges << [to, to.delete_prefix("@")] if to.start_with?("@")
            made = if node.is_a?(Prism::LocalVariableWriteNode) then @typed.locals.include?([entry.path, node.location.start_line, node.location.start_character_column])
                   else @typed.variables.include?([entry.path, node.location.start_line, node.name.to_s])
                   end
            literal << to if container?(node.value)
            at = node.is_a?(Prism::LocalVariableWriteNode) ? node.location.start_character_column : node.name.to_s
            sets << to if @typed.sets.include?([entry.path, node.location.start_line, at])
            arrays << to if made || container?(node.value)
            references(fn.name, node.value).each { edges << [to, _1] } if @unsure.include?(node) || !flat_at?([entry.path, node.location.start_line, at])
          when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::InstanceVariableAndWriteNode
            local = !node.is_a?(Prism::InstanceVariableAndWriteNode)
            to = local ? "#{fn.name}:#{node.name}" : node.name.to_s
            at = local ? node.location.start_character_column : node.name.to_s
            reads << to
            edges << [to, to.delete_prefix("@")] unless local
            literal << to if container?(node.value)
            # The checkers do not say of every such write what it stores, but
            # they do of what a call gives.
            single = node.value.is_a?(Prism::CallNode) && node.value.block.nil? && says?(entry.path, node.value, :gives)
            unless single || (!container?(node.value) && flat_at?([entry.path, node.location.start_line, at]))
              arrays << to
              # Not every guard that follows a local reads these writes, so
              # what one of them stores counts as changed.
              changed << to if local
            end
            # The type of the value may itself leave out a list that another
            # such write kept.
            references(fn.name, node.value).each { edges << [to, _1] }
          when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode
            if @typed.refused.include?([entry.path, node.location.start_line, "#{node.binary_operator}="])
              to = node.is_a?(Prism::LocalVariableOperatorWriteNode) ? "#{fn.name}:#{node.name}" : node.name.to_s
              [arrays, changed, reads].each { _1 << to }
            end
          when Prism::MatchRequiredNode, Prism::MatchPredicateNode, Prism::CaseMatchNode
            # A name in a pattern is another name of the value, or of a part.
            value = node.is_a?(Prism::CaseMatchNode) ? node.predicate : node.value
            matched = node.is_a?(Prism::CaseMatchNode) ? node.conditions.grep(Prism::InNode).map(&:pattern) : [node.pattern] #: Array[Prism::Node]
            matched.each { matched.concat(_1.compact_child_nodes) }
            from = references(fn.name, value)
            matched.each { |part| from.each { edges << ["#{fn.name}:#{part.name}", _1] } if part.is_a?(Prism::LocalVariableTargetNode) }
          when Prism::MultiWriteNode
            # Each target is a write of its own, as in `@xs, @n = [], 0`.
            CollectionFlow.written_targets(node).each do |target, value|
              to = target_name(fn, target)
              at = target.is_a?(Prism::LocalVariableTargetNode) ? target.location.start_character_column : target.name.to_s
              place = [entry.path, target.location.start_line, at] #: [String, Integer, Integer | String]
              reads << to
              edges << [to, to.delete_prefix("@")] if to.start_with?("@")
              literal << to if container?(value)
              sets << to if @typed.sets.include?(place)
              arrays << to if listed?(entry.path, target, value, node.value)
              references(fn.name, value).each { edges << [to, _1] } if @unsure.include?(target) || !flat_at?(place)
            end
            # `key, list = pair` gives a name to a part of the value, which
            # may be a collection that the value holds.
            from = references(fn.name, node.value).select { holding.include?(_1) }
            unless from.empty?
              targets = [*node.lefts, node.rest, *node.rights].compact #: Array[Prism::Node]
              targets.each { targets.concat(_1.compact_child_nodes) }
              targets.each do |part|
                case part
                when Prism::LocalVariableTargetNode then from.each { edges << ["#{fn.name}:#{part.name}", _1] }
                when Prism::InstanceVariableTargetNode then from.each { edges << [part.name.to_s, _1] }
                when Prism::GlobalVariableTargetNode, Prism::ClassVariableTargetNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::CallTargetNode,
                     Prism::IndexTargetNode
                  # The text does not say who reads it there.
                  changed.merge(from)
                end
              end
            end
          when Prism::ForwardingSuperNode
            # A bare super hands on what each parameter holds by then.
            changed.merge(parameter_names(fn).map { "#{fn.name}:#{_1}" })
          when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::YieldNode, Prism::SuperNode, Prism::SplatNode
            # A collection held in another collection, or handed to a block
            # or a super method, changes where the checker does not follow it.
            node.compact_child_nodes.each do |part|
              part = part.value if part.is_a?(Prism::AssocNode)
              # A keyword of a call, where the checker said that it holds none.
              next if plain.include?(part)

              part = part.arguments.first if part.is_a?(Prism::ArgumentsNode) && part.arguments.one?
              changed.merge(references(fn.name, part))
              part.compact_child_nodes.each { changed.merge(references(fn.name, _1)) } if part.is_a?(Prism::ArgumentsNode)
            end
          when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode,
               Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode
            # `xs[5] ||= x` stores as `xs[5] = x` does, and no call says so.
            # The collection may be one that a name further down holds, as
            # in `rows.first[0] ||= x`.
            changed.merge(references(fn.name, node.receiver))
            changed.merge(kept_elsewhere(fn, node.value)) unless node.is_a?(Prism::IndexTargetNode) || node.is_a?(Prism::CallTargetNode)
          when Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode, Prism::ClassVariableWriteNode,
               Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
               Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::OptionalParameterNode,
               Prism::OptionalKeywordParameterNode
            changed.merge(kept_elsewhere(fn, node.value))
          when Prism::CallNode
            if BY_NAME.include?(node.name) && (held_as = reference(fn.name, node)) && held_as.start_with?("@")
              references(fn.name, node.arguments&.arguments&.[](1)).each { edges << [held_as, _1] }
              arrays << held_as
              reads << held_as
            end
            formals = params[node.name]
            flats = flat_arguments(entry.path, node)
            plain.merge(flats)
            bound = Set.new #: Set[Prism::Node]
            if formals && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
              bindings(node, formals).each do |target, actual|
                bound << actual
                next if flats.include?(actual)

                references(fn.name, actual).each do |source|
                  edges << [source, target]
                  into_parameters << [source, target]
                end
                if container?(actual)
                  arrays << target
                  reads << target
                end
              end
            end
            node.arguments&.arguments&.each do |arg|
              escaped = [arg] #: Array[Prism::Node]
              escaped.each do |part|
                if part.is_a?(Prism::KeywordHashNode) || part.is_a?(Prism::AssocNode) ||
                   part.is_a?(Prism::SplatNode) || part.is_a?(Prism::AssocSplatNode)
                  escaped.concat(part.compact_child_nodes)
                elsif !bound.include?(part) && !flats.include?(part)
                  changed.merge(references(fn.name, part))
                end
              end
            end
            receivers = references(fn.name, node.receiver)
            # A block of a call on a collection may be handed the collection
            # or an element of it, which a write in the block changes.
            if node.block.is_a?(Prism::BlockNode) && !says?(entry.path, node, :each)
              receivers.product(block_names(node.block)).each { |receiver, name| edges << [receiver, "#{fn.name}:#{name}"] }
            end
            if %i[tap then yield_self].include?(node.name) && node.block
              alias_name = yielded(node.block)
              if alias_name
                receivers.each { edges << [_1, "#{fn.name}:#{alias_name}"] }
                # A collection that no name holds is one under the block's.
                [arrays, reads].each { _1 << "#{fn.name}:#{alias_name}" } if receivers.empty? && node.receiver && !says?(entry.path, node, :one)
              else
                changed.merge(receivers)
              end
            end
            # A block given by name is handed each element: a method's own
            # name says what it does, and any other object may do anything.
            if @typed.nested.include?([entry.path, node.location.start_line, node.name.to_s]) && node.block.is_a?(Prism::BlockArgumentNode)
              name = CollectionFlow.literal_name(node.block.expression)
              passed = PLACE_READS.include?(name) ? [] : references(fn.name, node.receiver) #: Array[String]
              [arrays, changed, reads].each { _1.merge(passed) }
            end
            # A list that no write names, such as the one `tap` hands to its
            # block or an element of another, is changed under each name that
            # the store reaches it by.
            at = [entry.path, node.location.start_line, node.name.to_s] #: [String, Integer, String]

            inside = node.receiver && receivers.empty? && takes_whole?(node) && !says?(entry.path, node, :one)
            stores = @typed.refused.include?(at) || (!node.block.nil? && MAKES.include?(node.name)) || inside
            named = [(node.receiver if stores), (node.arguments if @typed.handed.include?(at))].compact #: Array[Prism::Node]
            if stores || named.any?
              held = leading(entry.path, named, flats).flat_map { |part| references(fn.name, part) }
              # One branch of a receiver may have a name, and another none.
              if held.empty? || (stores && node.receiver && CollectionFlow.ends(node.receiver).any? { references(fn.name, _1).empty? })
                open << entry
                @nameless << node
                held |= [fn.name.to_s]
              end
              [arrays, changed, reads].each { _1.merge(held) }
            end
            if @typed.loose.include?(at)
              parts = [node.receiver, node.arguments].compact #: Array[Prism::Node]
              leading(entry.path, parts, flats).each { |part| references(fn.name, part).each { |ref| loose << [entry, ref] } }
            end
            merged.concat(receivers) if node.name == :merge && !says?(entry.path, node, :one)
            own.merge(receivers) if REFLECTS.include?(node.name) || ((sent = sent_name(node)) && REFLECTS.include?(sent))
            if @typed.stores.include?([entry.path, node.location.start_line, node.name.to_s]) && !node.block
              stored.concat(receivers)
            elsif !REFLECTS.include?(node.name) && !SENDS.include?(node.name) && says?(entry.path, node, :one)
              # The method has the name of a collection's and is another's:
              # `fragment.replace("b")` and `record.update(name:)` change none.
              next
            elsif MUTATORS.include?(node.name) || STORES.include?(node.name) || REFLECTS.include?(node.name) || mutating_send?(node)
              changed.merge(receivers)
            end
          end
        end
        # A binding or a string run in the frame reaches every local of the
        # def by name, and so may a send by a name the text does not give.
        framed = nodes.any? do |node|
          next false unless node.is_a?(Prism::CallNode)

          sent = sent_name(node)
          (FRAMES.include?(node.name) && (node.name == :binding || node.arguments)) ||
            (SENDS.include?(node.name) && (sent.nil? || FRAMES.include?(sent)))
        end
        if framed
          open << entry
          named = nodes.filter_map { _1.name if _1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::LocalVariableTargetNode) } | parameter_names(fn)
          named.each { changed << "#{fn.name}:#{_1}" }
          # `binding.local_variable_get(:rows)` gives any of them.
          named.each { edges << [fn.name.to_s, "#{fn.name}:#{_1}"] } if nodes.any? { _1.is_a?(Prism::CallNode) && _1.name == :local_variable_get }
        end
        # A method's result leaves the texts unless it is private: code
        # outside them may change a collection it hands out, or one held in
        # it. new hands out the object, not what initialize ends with.
        if (entry.visibility != :private || @named.include?(fn.name.to_s) || @named.include?(ANY_NAME)) && fn.name != :initialize
          given_out(fn, nodes).each { exposing.merge(handed(fn.name, _1, flat)) }
        end
        given_out(fn, nodes).each do |out|
          returning << fn.name.to_s if container?(out)
          references(fn.name, out).each { edges << [fn.name.to_s, _1] }
        end
      end
      into_parameters.each { |source, target| arrays << target if returning.include?(source) }
      # A name of no known type may be one of a set that another name holds.
      grow(sets, edges)
      changed.merge(merged.select { sets.include?(_1) })
      # A value of no known type that a collection of others leads to may
      # be one of those.
      grow(holding, edges)
      loose.each do |entry, ref|
        next unless holding.include?(ref)

        [arrays, changed, uses.fetch(entry)].each { _1 << ref }
      end
      # The checker takes a literal's type from its elements alone, so no
      # store in one is accepted.
      grow(literal, edges)
      changed.merge(stored.select { literal.include?(_1) || _1.start_with?("@") })
      # A local the method made itself is a new collection on each call,
      # so only the instance variables it may be count.
      loop do
        size = exposing.size
        edges.each { |a, b| exposing << a << b if exposing.include?(a) || exposing.include?(b) }
        break if exposing.size == size
      end
      changed.merge(exposing.select { _1.start_with?("@") })
      # Exposure can add changes but cannot create a collection. Keep the
      # first scan's writes for relatives even when this class needs no revisit.
      yield if block_given? && !arrays.empty?
      changed.merge(exposed)
      arrays.each { changed << _1 if _1.start_with?("@") } if exposed.include?(ANY_VARIABLE)
      [arrays, changed].each do |set|
        loop do
          size = set.size
          edges.each do |a, b|
            set << a << b if set.include?(a) || set.include?(b)
          end
          break if set.size == size
        end
      end
      variables = changed.select { _1.start_with?("@") }.to_set
      return variables if changed.empty? || arrays.empty?
      unsafe = arrays & changed
      grow(own, edges)
      own &= unsafe
      uses.each do |entry, reads|
        next if reads.disjoint?(unsafe)

        loc = entry.node.location
        doubt(entry, unsafe, open.include?(entry) || reads.intersect?(own))
        body = entry.node.body
        last = body.body.last if body.is_a?(Prism::StatementsNode)
        independent = last && %i[integer_node float_node string_node symbol_node true_node false_node nil_node].include?(last.type) &&
                      !entry.node.breadth_first_search { _1.is_a?(Prism::ReturnNode) }
        (loc.start_line..loc.end_line).each { @lines << [entry.path, _1] }
        part_writes(entry, arrays, unsafe)
        next if independent
        # The def's own calls and writes stay untyped through lines, so its
        # result can carry a changed collection only through the values it
        # ends with or returns.
        next unless carried?(entry.path, entry.node, unsafe)

        @defs << [entry.path, loc.start_line]
      end
      variables
    end

    # A class is scanned twice, and two defs may open on one line, which no
    # row of the checker tells apart.
    #: (Assigned::Def, Set[String], bool) -> void
    def doubt(entry, unsafe, open)
      place = [entry.path, entry.node.location.start_line] #: [String, Integer]
      before = @doubtful[place]
      @doubtful[place] = Widened::Held.new(entry:, unsafe: unsafe | (before&.unsafe || Set.new), open: open || (before&.open || false) || (!before.nil? && !before.entry.node.equal?(entry.node)))
    end

    #: (Widened::Held) -> Array[[String, Integer]]
    def lines_of(row)
      at = row.entry.node.location
      (at.start_line..at.end_line).map { [row.entry.path, _1] }
    end

    # How many calls of a name each line has. What the checker said of a call
    # is known by its line and name alone, so it counts where it said it of
    # each of them.
    #: (Array[Assigned::Def]) -> Hash[[String, Integer, String], Integer]
    def alike(methods)
      nodes = Set.new.compare_by_identity #: Set[Prism::Node]
      found = Hash.new(0) #: Hash[[String, Integer, String], Integer]
      methods.each do |entry|
        inner = [entry.node] #: Array[Prism::Node]
        inner.each do |node|
          inner.concat(node.compact_child_nodes)
          found[[entry.path, node.location.start_line, node.name.to_s]] += 1 if node.is_a?(Prism::CallNode) && nodes.add?(node)
        end
      end
      found
    end

    # Whether a call gives no collection that a name in its receiver holds: a
    # query may give the list of its records, and a block of `then` anything.
    #: (String, Prism::CallNode) -> bool
    def apiece?(path, call)
      return !%i[tap then yield_self].include?(call.name) && says?(path, call, :value) if LOADED.include?(call.name) || GIVES_BACK.include?(call.name)

      says?(path, call, :on)
    end

    # The writes that keep an old value: `x ||= value` and `x &&= value`.
    KEEPS = [Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode,
             Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode,
             Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode].freeze #: Array[untyped]

    # The nodes of the defs where the checker's type of a value says nothing:
    # it takes the type of `x ||= value` from the value written and leaves out
    # the old one, which may be a list, and any other name may carry it on. A
    # method that such a def hands one of those to is one of them, and one with
    # no parameters, as an action has none, is handed nothing. The memo a
    # def ends with is none, since its result is joined with the variable's
    # type (MemoEnds).
    #: (Array[Assigned::Def]) -> Set[Prism::Node]
    def unsure(methods)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      named = methods.select { _1.node.parameters }.group_by { _1.node.name }
      nodes = {} #: Hash[Assigned::Def, Array[Prism::Node]]
      nodes.compare_by_identity
      methods.each do |entry|
        inner = [entry.node] #: Array[Prism::Node]
        inner.each { inner.concat(_1.compact_child_nodes) }
        nodes[entry] = inner
      end
      queue = [] #: Array[Assigned::Def]
      methods.each do |entry|
        body = entry.node.body
        last = body.body.last if body.is_a?(Prism::StatementsNode)
        inner = nodes.fetch(entry)
        next if inner.none? { |node| KEEPS.include?(node.class) && !(node.equal?(last) && node.is_a?(Prism::InstanceVariableOrWriteNode)) }
        next queue << entry unless (carried = CollectionFlow.carried(inner))

        found.merge(carried)
        inner.each { |node| queue.concat(named.fetch(node.name, [])) if node.is_a?(Prism::CallNode) && node.arguments && carried.include?(node.arguments) }
      end
      whole = Set.new.compare_by_identity #: Set[Prism::Node]
      queue.each do |entry|
        next unless whole.add?(entry.node)

        found.merge(nodes.fetch(entry))
        nodes.fetch(entry).each { |node| queue.concat(named.fetch(node.name, [])) if node.is_a?(Prism::CallNode) && node.arguments }
      end
      found
    end

    # The nodes that ask a value which part of them runs.
    BRANCHES = [Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode, Prism::CaseNode, Prism::CaseMatchNode,
                Prism::AndNode, Prism::OrNode, Prism::RescueNode].freeze #: Array[untyped]
    # The nodes that hand a value on to another name, beside the writes.
    HANDS = [Prism::CallNode, Prism::YieldNode, Prism::SuperNode, Prism::ForNode, Prism::CaseMatchNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode].freeze #: Array[untyped]
    # The nodes and the calls that leave a branch.
    LEAVES = [Prism::ReturnNode, Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[untyped]
    STOPS = %i[raise fail throw exit exit! abort].freeze #: Array[Symbol]

    # The nodes of a def that carry a local that `||=` writes on: the ones
    # around a name of it, and around each name that one of those writes,
    # fills, or hands to a block. The checker may take a branch that asks it
    # for one that never runs, so a name written there is one too. Nil where
    # that cannot be told by names: another kind of memo, a frame handed
    # out, or such a branch that leaves.
    #: (Array[Prism::Node]) -> Set[Prism::Node]?
    def self.carried(nodes)
      names = Set.new #: Set[Symbol]
      nodes.each do |node|
        return if node.is_a?(Prism::CallNode) && (FRAMES.include?(node.name) || SENDS.include?(node.name))
        next unless KEEPS.include?(node.class)
        return unless node.is_a?(Prism::LocalVariableOrWriteNode) || node.is_a?(Prism::LocalVariableAndWriteNode)

        names << node.name
      end
      inner = {} #: Hash[Prism::Node, Array[Prism::Node]]
      inner.compare_by_identity
      nodes.reverse_each { |node| inner[node] = [node, *node.compact_child_nodes.flat_map { inner.fetch(_1) }] }
      loop do
        found = Set.new.compare_by_identity #: Set[Prism::Node]
        nodes.each { |node| found << node if inner.fetch(node).any? { |each| named_by(each).any? { names.include?(_1) } } }
        before = names.size
        nodes.each do |node|
          next unless found.include?(node)

          around = inner.fetch(node)
          # What takes such a value may keep it in anything it reaches, and a
          # name of a part of that may stand on either side of a write.
          names.merge(around.flat_map { named_by(_1) }) if HANDS.include?(node.class) || node.class.name.to_s.match?(/(?:Write|ParameterNode|Target)/)
          next unless BRANCHES.include?(node.class)
          next unless node.compact_child_nodes.any? { |child| found.include?(child) && !child.is_a?(Prism::StatementsNode) && !child.is_a?(Prism::ElseNode) }
          return if around.any? { LEAVES.include?(_1.class) || (_1.is_a?(Prism::CallNode) && STOPS.include?(_1.name)) }

          names.merge(around.flat_map { written_by(_1) })
        end
        return found if names.size == before
      end
    end

    # The names of the variables that a node reads or writes itself.
    #: (Prism::Node) -> Array[Symbol]
    def self.named_by(node)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode then [node.name]
      when Prism::ItLocalVariableReadNode then [:it]
      else written_by(node)
      end
    end

    # The names of the variables that a node writes itself, the parameters of
    # a block among them.
    #: (Prism::Node) -> Array[Symbol]
    def self.written_by(node)
      return [:it] if node.is_a?(Prism::ItParametersNode)
      return %i[_1 _2 _3 _4 _5 _6 _7 _8 _9] if node.is_a?(Prism::NumberedParametersNode)

      name = node.class.name.to_s
      return [] unless name.match?(/(?:Local|Instance|Class|Global)Variable\w*(?:Write|Target)Node\z|ParameterNode\z|BlockLocalVariableNode\z/) && node.respond_to?(:name)

      [node.__send__(:name)].compact
    end

    # The calls on a value that holds no collection. What one gives comes
    # from no name its receiver is written with.
    #: (Array[Assigned::Def]) -> Set[Prism::Node]
    def apiece(methods)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      methods.each do |entry|
        nodes = [entry.node] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          found << node if node.is_a?(Prism::CallNode) && node.receiver && !node.receiver.is_a?(Prism::SelfNode) && apiece?(entry.path, node)
        end
      end
      found
    end

    # Record both positive and negative answers. A later round may have
    # learned about calls whose results this scan never needed.
    #: (Array[untyped]) -> bool
    def flat_at?(place)
      @flat_reads.fetch(place) { @flat_reads[place] = @typed.flat.include?(place) }
    end

    # With the same code and all other inputs fixed, the scan takes the
    # same branches if every membership question still has its answer.
    #: (Typed) -> bool
    def same_answers?(other)
      @typed.with(flat: other.flat) == other && @flat_reads.all? { |place, answer| other.flat.include?(place) == answer }
    end

    # Whether the checker said of a value of a call that it holds no
    # collection, or of its receiver that it is none.
    #: (String, Prism::CallNode, Symbol | Integer | String) -> bool
    def says?(path, call, value)
      return false if @unsure.include?(call)

      at = [path, call.location.start_line, call.name.to_s] #: [String, Integer, String]
      flat_at?([*at, value]) && @typed.rows.fetch(at, 0) >= @alike[at]
    end

    # The arguments of a call that hold no collection.
    #: (String, Prism::CallNode) -> Set[Prism::Node]
    def flat_arguments(path, call)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      (call.arguments&.arguments || []).each_with_index do |given, index|
        if given.is_a?(Prism::KeywordHashNode)
          given.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

            found << pair.value if says?(path, call, key.unescaped)
          end
        elsif says?(path, call, index)
          found << given
        end
      end
      found
    end

    # The names whose collection, or a part of it, a write puts where no name
    # of this scan stands for it: a global, a constant, an attribute of
    # another object, the default of a lambda's parameter.
    # @rbs fn: Prism::DefNode
    # @rbs value: Prism::Node
    #: (Prism::DefNode, Prism::Node) -> Array[String]
    def kept_elsewhere(fn, value)
      value.is_a?(Prism::CallNode) && Places::COUNTS.include?(value.name) ? [] : references(fn.name, value)
    end

    # The nodes that hold a collection which a call reaches in what it is
    # made on or given. An argument that the checker said holds none leads to
    # none, whatever names it is written with, as `where(user_id: id).tap { }`.
    # @rbs path: String
    # @rbs parts: Array[Prism::Node]
    # @rbs flats: Set[Prism::Node] -- the call's own arguments that hold none
    #: (String, Array[Prism::Node], Set[Prism::Node]) -> Array[Prism::Node]
    def leading(path, parts, flats)
      left = flats.dup
      found = [] #: Array[Prism::Node]
      parts = parts.dup
      while (part = parts.shift)
        next if left.include?(part)

        found << part
        left.merge(flat_arguments(path, part)) if part.is_a?(Prism::CallNode)
        parts.concat(part.compact_child_nodes)
      end
      found
    end

    # @rbs fn: Prism::DefNode
    #: (Prism::DefNode) -> Array[Symbol]
    def parameter_names(fn)
      nodes = [fn.parameters].compact #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.filter_map do |node|
        case node
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::RestParameterNode, Prism::KeywordRestParameterNode
          node.name
        end
      end
    end

    # @rbs names: Set[String]
    # @rbs edges: Array[[String, String]]
    #: (Set[String], Array[[String, String]]) -> void
    def grow(names, edges)
      loop do
        size = names.size
        edges.each { |a, b| names << a << b if names.include?(a) || names.include?(b) }
        break if names.size == size
      end
    end

    # The variables that hold a tuple or a record whose value the texts let
    # go of somewhere, where any code may move its elements, and the ones
    # that hold another collection whose value ends a block or a case takes;
    # and every variable that holds a tuple or another collection.
    # @rbs methods: Array[Assigned::Def]
    #: (Array[Assigned::Def]) -> [Set[String], Set[String]]
    def let_go(methods)
      gone = Set.new #: Set[String]
      held = Set.new #: Set[String]
      nested = Set.new #: Set[String]
      other = Set.new #: Set[String]
      same = [] #: Array[[String, String]]
      given = [] #: Array[[String, String]]
      found = [] #: Array[[Assigned::Def, String, Prism::Node]]
      methods.each do |entry|
        nodes = [entry.node] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          line = node.location.start_line
          case node
          when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
            found << [entry, named_value(entry, node), node]
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
            name = named_value(entry, node)
            found << [entry, name, node]
            at = node.is_a?(Prism::LocalVariableWriteNode) ? node.location.start_character_column : node.name.to_s
            value = node.value
            held << name if @typed.places.include?([entry.path, line, at])
            nested << name if @typed.nested.include?([entry.path, line, at])
            other << name if container?(value) || (node.is_a?(Prism::LocalVariableWriteNode) ? @typed.locals : @typed.variables).include?([entry.path, line, at])
            same << [name, named_value(entry, value)] if value.is_a?(Prism::LocalVariableReadNode) || value.is_a?(Prism::InstanceVariableReadNode)
          when Prism::MultiWriteNode
            CollectionFlow.written_targets(node).each do |target, value|
              name = target_name(entry.node, target)
              at = target.is_a?(Prism::LocalVariableTargetNode) ? target.location.start_character_column : target.name.to_s
              place = [entry.path, target.location.start_line, at] #: [String, Integer, Integer | String]
              held << name if @typed.places.include?(place)
              nested << name if @typed.nested.include?(place)
              other << name if listed?(entry.path, target, value, node.value)
              same << [name, named_value(entry, value)] if value.is_a?(Prism::LocalVariableReadNode) || value.is_a?(Prism::InstanceVariableReadNode)
            end
          when Prism::CallNode
            on = node.receiver
            if on.is_a?(Prism::LocalVariableReadNode) || on.is_a?(Prism::InstanceVariableReadNode)
              # A parallel assignment can lack a type at the target. The
              # receiver of a later call can still show a nested collection.
              place = [entry.path, line, node.name.to_s] #: [String, Integer, Integer | String]
              held << named_value(entry, on) if @typed.places.include?(place)
              nested << named_value(entry, on) if @typed.nested.include?(place)
            end
            # A block over a collection of others is handed one of them.
            from = reference(entry.node.name, on)
            block_names(node.block).each { given << [from, "#{entry.node.name}:#{_1}"] } if from && node.block.is_a?(Prism::BlockNode)
          end
        end
      end
      [held, nested, other].each { grow(_1, same) }
      loop do
        size = nested.size
        given.each { |from, name| nested << name if nested.include?(from) }
        break if nested.size == size
      end
      other.merge(nested)
      flows = {} #: Hash[Assigned::Def, Places]
      found.each do |entry, name, node|
        next if gone.include?(name) || !(held.include?(name) || other.include?(name))

        flow = (flows[entry] ||= Places.new(entry.node, PLACE_READS, PLACE_BACK, GIVES_BACK, ->(call) { drops?(entry, call) }))
        gone << name if (held.include?(name) && !flow.kept?(node)) || flow.leaves?(node, nested.include?(name))
      end
      [gone, held | nested]
    end

    # Whether a call is an iterator of Ruby's own that takes no notice of what
    # its block ends with. A method of the name that the code gives may be one
    # of a subclass, or take the place of Ruby's, and so may one of the `each`
    # that the iterator runs.
    # @rbs entry: Assigned::Def
    # @rbs call: Prism::CallNode
    #: (Assigned::Def, Prism::CallNode) -> bool
    def drops?(entry, call)
      return false unless @typed.drops.include?([entry.path, call.location.start_line, call.name.to_s])

      !replaced?(call.name) && !(BY_EACH.include?(call.name) && replaced?(:each))
    end

    # Whether any code of the app may give a method the name: by a def, an
    # alias, a macro such as `def_delegators`, or a `send` of one of them, in
    # a file that the check reads or in one that it leaves out.
    #: (Symbol) -> bool
    def replaced?(name)
      @replaced.fetch(name) do
        definitions = (@beside_definitions ||= Redefined.definitions(@beside))
        @replaced[name] = @code.may_define?(name) || ClosedWorld.may_define?(@beside, name.to_s, definitions:)
      end
    end

    # The name a scan gives the variable a node reads or writes.
    # @rbs entry: Assigned::Def
    # @rbs node: Prism::LocalVariableReadNode | Prism::LocalVariableWriteNode | Prism::InstanceVariableReadNode | Prism::InstanceVariableWriteNode | Prism::InstanceVariableOrWriteNode
    #: (Assigned::Def, Prism::LocalVariableReadNode | Prism::LocalVariableWriteNode | Prism::InstanceVariableReadNode | Prism::InstanceVariableWriteNode | Prism::InstanceVariableOrWriteNode) -> String
    def named_value(entry, node)
      node.name.start_with?("@") ? node.name.to_s : "#{entry.node.name}:#{node.name}"
    end

    # The locals and instance variables a multiple assignment writes, each
    # with the element it takes, or nil where the text does not show which:
    # the value is no array literal, or a splat stands in the way.
    # @rbs node: Prism::MultiWriteNode | Prism::MultiTargetNode
    # @rbs value: Prism::Node?
    #: (Prism::MultiWriteNode | Prism::MultiTargetNode, ?Prism::Node?) -> Array[[Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode, Prism::Node?]]
    def self.written_targets(node, value = node.is_a?(Prism::MultiWriteNode) ? node.value : nil)
      elements = value.elements if value.is_a?(Prism::ArrayNode) && value.elements.grep(Prism::SplatNode).empty? && !node.rest.is_a?(Prism::SplatNode)
      found = [] #: Array[[Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode, Prism::Node?]]
      [*node.lefts, node.rest, *node.rights].compact.each_with_index do |part, index|
        target = part.is_a?(Prism::SplatNode) ? part.expression : part
        case target
        when Prism::LocalVariableTargetNode, Prism::InstanceVariableTargetNode then found << [target, elements&.at(index)]
        when Prism::MultiTargetNode then found.concat(written_targets(target, elements&.at(index)))
        end
      end
      found
    end

    # The name a scan gives the variable a target writes.
    # @rbs fn: Prism::DefNode
    # @rbs target: Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode
    #: (Prism::DefNode, Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode) -> String
    def target_name(fn, target) = target.is_a?(Prism::LocalVariableTargetNode) ? "#{fn.name}:#{target.name}" : target.name.to_s

    # The values that hold no collection by their text, and the reads, which
    # say through the edges what they hold.
    PLAIN = [Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode,
             Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode].freeze #: Array[singleton(Prism::Node)]

    # Whether a target may take a collection. The checkers say no type of a
    # local's, so there the value it takes says it.
    # @rbs path: String
    # @rbs target: Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode
    # @rbs value: Prism::Node?
    # @rbs whole: Prism::Node
    #: (String, Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode, Prism::Node?, Prism::Node) -> bool
    def listed?(path, target, value, whole)
      return true if container?(value)
      return @typed.variables.include?([path, target.location.start_line, target.name.to_s]) if target.is_a?(Prism::InstanceVariableTargetNode)

      !(PLAIN.any? { value.is_a?(_1) } || (value.is_a?(Prism::CallNode) && says?(path, value, :value)) || (value.nil? && whole.is_a?(Prism::CallNode) && says?(path, whole, :parts)))
    end

    # The names whose collection a value may be: the branches of a
    # condition, the sides of an `||`, and the value of a write.
    # @rbs method: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> Array[String]
    def references(method, node)
      case node
      when nil then []
      # What a condition asks is not what it gives.
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode
        (node.compact_child_nodes - [node.predicate]).flat_map { references(method, _1) }
      when Prism::ParenthesesNode, Prism::StatementsNode, Prism::BeginNode, Prism::ElseNode, Prism::CaseMatchNode,
           Prism::WhenNode, Prism::InNode, Prism::OrNode, Prism::AndNode, Prism::RescueNode, Prism::RescueModifierNode, Prism::EnsureNode
        node.compact_child_nodes.flat_map { references(method, _1) }
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
        ["#{method}:#{node.name}", *references(method, node.value)]
      when Prism::CallNode
        # A write gives back what it was given, whatever its method gives.
        return references(method, node.arguments&.arguments&.last) if node.attribute_write?

        # The receiver may be any of the names that a value in parentheses is.
        none = [] #: Array[String]
        own = if @apiece.include?(node) then none
              elsif node.receiver.is_a?(Prism::ParenthesesNode) || node.receiver.is_a?(Prism::CallNode) then references(method, node.receiver)
              else [reference(method, node)].compact
              end
        [*own, *yielded_back(node).flat_map { references(method, _1) }].uniq
      else [reference(method, node)].compact
      end
    end

    # What a call may give back that a block or a lambda handed to it, or to
    # a call it is made on, ends with, as `fetch(:key) { list }` does, or
    # leaves with by a `next`, a `break`, or a lambda's `return`. What a block
    # ends with of its own parameters is the receiver's already.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def yielded_back(call)
      receiver = call.receiver
      receiver = CollectionFlow.ends(receiver).first if receiver.is_a?(Prism::ParenthesesNode)
      found = receiver.is_a?(Prism::CallNode) ? yielded_back(receiver) : [] #: Array[Prism::Node]
      [(receiver if receiver.is_a?(Prism::LambdaNode)), call.block, *call.arguments&.arguments].each do |given|
        given = given.expression if given.is_a?(Prism::BlockArgumentNode)
        next unless given.is_a?(Prism::BlockNode) || given.is_a?(Prism::LambdaNode)

        body = given.body
        last = body.is_a?(Prism::StatementsNode) ? body.body.last : body
        own = given.is_a?(Prism::BlockNode) ? block_names(given) : [] #: Array[Symbol]
        ends = [last] #: Array[Prism::Node?]
        inner = [body].compact #: Array[Prism::Node]
        inner.each do |node|
          inner.concat(node.compact_child_nodes)
          ends.concat(node.arguments&.arguments || []) if node.is_a?(Prism::BreakNode) || node.is_a?(Prism::NextNode) ||
                                                             (node.is_a?(Prism::ReturnNode) && given.is_a?(Prism::LambdaNode))
        end
        ends.each { |node| found << node if node && !(node.is_a?(Prism::LocalVariableReadNode) && own.include?(node.name)) }
      end
      found
    end

    # Sorts the instance variable writes of a held def into the ones that
    # stand apart from its collections and the ones that keep the hold.
    # Every node that names a variable and is no plain write is held.
    # @rbs entry: Assigned::Def
    # @rbs arrays: Set[String]
    # @rbs unsafe: Set[String]
    #: (Assigned::Def, Set[String], Set[String]) -> void
    def part_writes(entry, arrays, unsafe)
      nodes = [entry.node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      named = nodes.filter_map { naming(_1) }.tally
      # A super with no arguments and a frame handed out read every
      # parameter without naming it.
      open = nodes.any? do |node|
        node.is_a?(Prism::ForwardingSuperNode) ||
          (node.is_a?(Prism::CallNode) && (FRAMES.include?(node.name) || SENDS.include?(node.name)))
      end
      required = open ? Set.new : plain_parameters(entry.node) #: Set[Symbol]
      tainted = tainted_by(entry.path, entry.node, unsafe)
      nodes.each do |node|
        part_arguments(entry, node) { |value| clear_value?(entry.node, value, unsafe, tainted, open) } if node.is_a?(Prism::CallNode)
        case node
        when Prism::InstanceVariableWriteNode
          place = [entry.path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
          @shared << place unless fresh_value?(node.value) && (@fresh[place] ||= node).equal?(node)
          # A class is scanned twice, so the same node may come again; a
          # second one on the line cannot be told from it by the checker's row.
          # The type of a variable that holds a changed collection says what
          # its elements are, whatever wrote it.
          free = apart_value?(entry.node, node, named, required, arrays) ||
                 (!unsafe.include?(node.name.to_s) && !tainted.include?(node.name.to_s) && clear_value?(entry.node, node.value, unsafe, tainted, open))
          if free && (@apart[place] ||= node).equal?(node)
            next
          end

          @held << place
        when Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode
          @held << [entry.path, node.location.start_line, node.name.to_s]
          @shared << [entry.path, node.location.start_line, node.name.to_s]
        end
      end
    end

    # Sorts the arguments of a call of a held def as part_writes sorts its
    # writes. The checker's row says a call's line and name, and the place
    # or the keyword of each argument, so one that is not clear in any call
    # of the name on the line holds the place, and so does each one after a
    # splat, whose place the text does not say.
    # @rbs entry: Assigned::Def
    # @rbs call: Prism::CallNode
    #: (Assigned::Def, Prism::CallNode) { (Prism::Node) -> bool } -> void
    def part_arguments(entry, call)
      place = [entry.path, call.location.start_line, call.name.to_s] #: [String, Integer, String]
      given = call.arguments&.arguments || []
      given.each_with_index do |value, index|
        break @spread << place if value.is_a?(Prism::SplatNode) || value.is_a?(Prism::ForwardingArgumentsNode)

        if value.is_a?(Prism::KeywordHashNode)
          value.elements.each do |pair|
            next @spread << place unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

            (yield(pair.value) ? @clear : @carried) << [place, key.unescaped]
          end
        else
          (yield(value) ? @clear : @carried) << [place, index]
        end
      end
    end

    # A literal that holds nothing has its type whatever the def does. A
    # parameter does where the def names it and the variable at this write
    # alone: the write then says what it would say in a def of its own.
    # @rbs fn: Prism::DefNode
    # @rbs write: Prism::InstanceVariableWriteNode
    # @rbs named: Hash[Symbol, Integer]
    # @rbs required: Set[Symbol]
    # @rbs arrays: Set[String]
    #: (Prism::DefNode, Prism::InstanceVariableWriteNode, Hash[Symbol, Integer], Set[Symbol], Set[String]) -> bool
    def apart_value?(fn, write, named, required, arrays)
      value = write.value
      return true if scalar?(value)
      return false unless value.is_a?(Prism::LocalVariableReadNode) && required.include?(value.name)

      # The parameter itself and this read are the two nodes that name it.
      named[value.name] == 2 && named[write.name] == 1 &&
        !arrays.include?("#{fn.name}:#{value.name}") && !arrays.include?(write.name.to_s)
    end

    # Whether a value reads nothing that one of the unsafe collections can
    # reach (carries?), so the checker types it as in a def that changes
    # none. What a frame handed out or a name sent may write in a local is
    # not known, so a value that reads one is not clear in such a def. A new
    # list or hash takes its type from its elements, which later code may
    # change, wherever in the value it stands.
    # @rbs fn: Prism::DefNode
    # @rbs value: Prism::Node
    # @rbs unsafe: Set[String]
    # @rbs tainted: Set[String]
    # @rbs open: bool
    #: (Prism::DefNode, Prism::Node, Set[String], Set[String], bool) -> bool
    def clear_value?(fn, value, unsafe, tainted, open)
      return false if carries?(fn, value, unsafe, tainted)

      value.breadth_first_search { container?(_1) || (open && _1.is_a?(Prism::LocalVariableReadNode)) }.nil?
    end

    # Whether a value is a literal that holds nothing of the def: a scalar,
    # an empty list or hash, or a new Hash, whose block makes elements and
    # never the class.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def fresh_value?(value)
      case value
      when Prism::ArrayNode, Prism::HashNode then value.elements.empty?
      when Prism::CallNode
        on = value.receiver
        value.name == :new && on.is_a?(Prism::ConstantReadNode) && on.name == :Hash && value.arguments.nil?
      else scalar?(value)
      end
    end

    # The parameters a caller always gives, so the value is the caller's.
    # @rbs fn: Prism::DefNode
    #: (Prism::DefNode) -> Set[Symbol]
    def plain_parameters(fn)
      params = fn.parameters or return Set.new
      [*params.requireds, *params.posts, *params.keywords].filter_map do |param|
        param.name if param.is_a?(Prism::RequiredParameterNode) || param.is_a?(Prism::RequiredKeywordParameterNode)
      end.to_set
    end

    # The local or instance variable a node reads, writes, or binds.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def naming(node)
      case node
      when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
           Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode,
           Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
           Prism::OptionalKeywordParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode,
           Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        node.name
      end
    end

    # Whether a value the def ends with or returns may carry one of the
    # unsafe collections: it reads one, a local written from such a value,
    # a block's parameter, or yield or super, which hand over values the
    # text does not show, or it sends a name or reflects. Everything else
    # is a value the checker types without the collection.
    # @rbs path: String
    # @rbs fn: Prism::DefNode
    # @rbs unsafe: Set[String]
    #: (String, Prism::DefNode, Set[String]) -> bool
    def carried?(path, fn, unsafe)
      tainted = tainted_by(path, fn, unsafe)
      nodes = [fn] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      body = fn.body
      last = body.is_a?(Prism::StatementsNode) ? body.body.last : body
      outs = [last] + nodes.filter_map { _1.arguments if _1.is_a?(Prism::ReturnNode) } #: Array[Prism::Node?]
      outs.any? { carries?(fn, _1, unsafe, tainted) }
    end

    # The locals of a def that may hold one of the unsafe collections or a
    # value from one, as references: each that a block's parameters, a rescue,
    # a for, or a multiple write names, and each written from such a value.
    # @rbs path: String
    # @rbs fn: Prism::DefNode
    # @rbs unsafe: Set[String]
    #: (String, Prism::DefNode, Set[String]) -> Set[String]
    def tainted_by(path, fn, unsafe)
      nodes = [fn] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      # Every local a block's parameters, a rescue, a for, or a multiple
      # write names holds a value the text does not settle here.
      tainted = nodes.filter_map { "#{fn.name}:#{_1.name}" if _1.is_a?(Prism::LocalVariableTargetNode) }.to_set
      nodes.each do |node|
        next unless (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && node.parameters

        named = [node.parameters] #: Array[Prism::Node]
        named.each { named.concat(_1.compact_child_nodes) }
        named.each do |part|
          name = case part
                 when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
                      Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
                   part.name
                 when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
                   part.name
                 end
          tainted << "#{fn.name}:#{name}" if name
        end
      end
      writes = [] #: Array[[String, Prism::Node]]
      meetings = [] #: Array[[Array[Prism::Node], Array[Prism::Node], Prism::Node?]]
      plain = nodes.filter_map { naming(_1) unless _1.is_a?(Prism::LocalVariableReadNode) || _1.is_a?(Prism::InstanceVariableReadNode) }.tally #: Hash[Symbol, Integer]
      nodes.each do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          writes << ["#{fn.name}:#{node.name}", node.value]
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode
          writes << [node.name.to_s, node.value]
        when Prism::CallTargetNode, Prism::IndexTargetNode
          tainted.merge(names_in(fn, node.receiver))
        when Prism::CallNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          meetings << meeting(path, node)
        end
      end
      loop do
        size = tainted.size
        # A value may be the object that a name it reads holds, so what is
        # put in through one name is read through the other.
        writes.each do |name, value|
          tainted << name if carries?(fn, value, unsafe, tainted)
          tainted.merge(names_in(fn, value)) if tainted.include?(name)
        end
        # What a call is given may be kept in any object that the call sees.
        meetings.each do |given, takers, block|
          next unless given.any? { carries?(fn, _1, unsafe, tainted) } || (block && lends?(fn, block, unsafe, tainted, plain))

          takers.each { tainted.merge(names_in(fn, _1)) }
        end
        break if tainted.size == size
      end
      tainted
    end

    # The values that meet in a call, the ones among them that may keep
    # another, and the block. The receiver or an argument that the checker
    # says holds no collection keeps nothing: the types of its methods are
    # the same whatever it was given. The checker may say so of an element
    # that is wrong, so such a value still counts among the first.
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> [Array[Prism::Node], Array[Prism::Node], Prism::Node?]
    def meeting(path, node)
      return [node.compact_child_nodes, node.compact_child_nodes, nil] unless node.is_a?(Prism::CallNode)

      flat = flat_arguments(path, node)
      given = (node.arguments&.arguments || []).flat_map { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.map { |pair| pair.is_a?(Prism::AssocNode) ? pair.value : pair } : [part] } #: Array[Prism::Node]
      block = node.block
      given << block if block.is_a?(Prism::BlockArgumentNode)
      receiver = node.receiver
      takers = given.reject { flat.include?(_1) }
      takers << receiver if receiver && !says?(path, node, :on)
      [[receiver, *given].compact, takers, (block if block.is_a?(Prism::BlockNode))]
    end

    # Whether the body of a block reads a value of an unsafe collection by a
    # name from outside it. What it reads by a name that a block's
    # parameters alone bind came from a call, whose own values are met there.
    # @rbs fn: Prism::DefNode
    # @rbs block: Prism::Node
    # @rbs unsafe: Set[String]
    # @rbs tainted: Set[String]
    # @rbs bound: Hash[Symbol, Integer]
    #: (Prism::DefNode, Prism::Node, Set[String], Set[String], Hash[Symbol, Integer]) -> bool
    def lends?(fn, block, unsafe, tainted, bound)
      nodes = [block] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      own = nodes.flat_map { _1.is_a?(Prism::BlockNode) ? block_names(_1) : [] }.tally
      nodes.any? do |part|
        next false if part.is_a?(Prism::ItLocalVariableReadNode)
        next false if part.is_a?(Prism::LocalVariableReadNode) && own.key?(part.name) && bound.fetch(part.name, 0) <= own.fetch(part.name)

        carrier?(fn, part, unsafe, tainted)
      end
    end

    # The locals and instance variables that a node reads, as references.
    # @rbs fn: Prism::DefNode
    # @rbs node: Prism::Node
    #: (Prism::DefNode, Prism::Node) -> Array[String]
    def names_in(fn, node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.filter_map do |part|
        case part
        when Prism::LocalVariableReadNode then "#{fn.name}:#{part.name}"
        when Prism::InstanceVariableReadNode then part.name.to_s
        end
      end
    end

    # @rbs fn: Prism::DefNode
    # @rbs node: Prism::Node?
    # @rbs unsafe: Set[String]
    # @rbs tainted: Set[String]
    #: (Prism::DefNode, Prism::Node?, Set[String], Set[String]) -> bool
    def carries?(fn, node, unsafe, tainted)
      return false if node.nil?

      found = [node] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
      found.any? { carrier?(fn, _1, unsafe, tainted) }
    end

    # @rbs fn: Prism::DefNode
    # @rbs part: Prism::Node
    # @rbs unsafe: Set[String]
    # @rbs tainted: Set[String]
    #: (Prism::DefNode, Prism::Node, Set[String], Set[String]) -> bool
    def carrier?(fn, part, unsafe, tainted)
      case part
      when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::InstanceVariableReadNode,
           Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode
        !part.is_a?(Prism::InstanceVariableReadNode) || unsafe.include?(part.name.to_s) || tainted.include?(part.name.to_s)
      # The parameter of a block that names none.
      when Prism::ItLocalVariableReadNode then true
      when Prism::LocalVariableReadNode
        name = "#{fn.name}:#{part.name}"
        part.name.match?(/\A_[1-9]\z/) || unsafe.include?(name) || tainted.include?(name)
      when Prism::CallNode
        SENDS.include?(part.name) || REFLECTS.include?(part.name) || FRAMES.include?(part.name) || @nameless.include?(part) ||
          ((part.receiver.nil? || part.receiver.is_a?(Prism::SelfNode)) && unsafe.include?(part.name.to_s))
      else
        false
      end
    end

    # A hash literal is typed by its elements as an array literal is. An
    # empty one is `::Hash[untyped, untyped]` to the checker, which no
    # later write can make wrong.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def container?(node)
      node.is_a?(Prism::ArrayNode) || (node.is_a?(Prism::HashNode) && !node.elements.empty?)
    end

    # Every name a block's parameters bind.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Array[Symbol]
    def block_names(block)
      params = block.parameters
      return %i[_1 _2 _3 _4 _5 _6 _7 _8 _9] if params.is_a?(Prism::NumberedParametersNode)
      return [:it] if params.is_a?(Prism::ItParametersNode)
      return [] unless params.is_a?(Prism::BlockParametersNode)

      names = [] #: Array[Symbol]
      nodes = [params] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
             Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
          names << node.name
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
          (name = node.name) && names << name
        end
      end
      names
    end

    # The name a send gives as a literal, nil for any other.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Symbol?
    def sent_name(call)
      return unless SENDS.include?(call.name)

      CollectionFlow.literal_name(call.arguments&.arguments&.first)
    end

    # The names of a scan whose every write is a collection literal of
    # scalars, keys and values alike: an element read from one is no
    # collection that the reader shares.
    # @rbs methods: Array[Assigned::Def]
    #: (Array[Assigned::Def]) -> Set[String]
    def flat_literals(methods)
      flat = Set.new #: Set[String]
      other = Set.new #: Set[String]
      methods.each do |entry|
        fn = entry.node
        nodes = [fn] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.each do |node|
          case node
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
            name = node.is_a?(Prism::LocalVariableWriteNode) ? "#{fn.name}:#{node.name}" : node.name.to_s
            (scalars?(node.value) ? flat : other) << name
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableAndWriteNode,
               Prism::LocalVariableOrWriteNode
            other << "#{fn.name}:#{node.name}"
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableAndWriteNode
            other << node.name.to_s
          end
        end
      end
      flat - other
    end

    # Whether a node is a collection literal whose every key and value is
    # a scalar literal.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def scalars?(node)
      case node
      when Prism::ArrayNode then node.elements.all? { scalar?(_1) }
      when Prism::HashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && scalar?(_1.key) && scalar?(_1.value) }
      else false
      end
    end

    # The names whose collection a value may be, or hold, as a method hands
    # it out: the variable itself, a call on it that can give back its
    # receiver, or an element of one not known to hold only scalars.
    # @rbs method: Symbol
    # @rbs node: Prism::Node?
    # @rbs flat: Set[String]
    #: (Symbol, Prism::Node?, Set[String]) -> Array[String]
    def handed(method, node, flat)
      none = [] #: Array[String]
      case node
      when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode then ["#{method}:#{node.name}"]
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode then [node.name.to_s]
      when Prism::CallNode
        return [node.name.to_s] if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        return none if @apiece.include?(node)

        named = SENDS.include?(node.name) ? sent_name(node) : node.name
        returns_self = named.nil? || node.block || named.end_with?("!") || SELF_RETURNING.include?(named) ||
                       MUTATORS.include?(named) || REFLECTS.include?(named) || SENDS.include?(named)
        handed(method, node.receiver, flat).select { returns_self || !flat.include?(_1) } | yielded_back(node).flat_map { handed(method, _1, flat) }
      else
        ends = CollectionFlow.ends(node)
        ends == [node] ? none : ends.flat_map { handed(method, _1, flat) }
      end
    end

    # What a def may give back: what its body ends with, and what each
    # `return` gives.
    # @rbs fn: Prism::DefNode
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::DefNode, Array[Prism::Node]) -> Array[Prism::Node]
    def given_out(fn, nodes)
      returned = nodes.flat_map { _1.is_a?(Prism::ReturnNode) ? _1.arguments&.arguments || [] : [] } #: Array[Prism::Node]
      [fn.body, *returned].flat_map { CollectionFlow.ends(_1) }
    end

    # The parts that a value may be: the last statement of a body, each
    # branch of a condition, both sides of an `||`, what a rescue gives in
    # place of the body, and what a `break` leaves a loop with.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.ends(node)
      parts = case node
      when nil then return []
      when Prism::StatementsNode then [node.body.last]
      when Prism::ParenthesesNode then [node.body]
      when Prism::IfNode then [node.statements, node.subsequent]
      when Prism::UnlessNode then [node.statements, node.else_clause]
      when Prism::ElseNode, Prism::WhenNode, Prism::InNode then [node.statements]
      when Prism::CaseNode, Prism::CaseMatchNode then [*node.conditions, node.else_clause]
      when Prism::OrNode, Prism::AndNode then [node.left, node.right]
      when Prism::BeginNode then [node.statements, node.rescue_clause, node.else_clause]
      when Prism::RescueNode then [node.statements, node.subsequent]
      when Prism::RescueModifierNode then [node.expression, node.rescue_expression]
      when Prism::WhileNode, Prism::UntilNode, Prism::ForNode
        inner = [node] #: Array[Prism::Node]
        inner.each { inner.concat(_1.compact_child_nodes) }
        inner.flat_map { _1.is_a?(Prism::BreakNode) ? _1.arguments&.arguments || [] : [] }
      else return [node]
      end #: Array[Prism::Node?]
      parts.flat_map { ends(_1) }
    end

    # Whether a send may store in its receiver. The checker looks at nothing
    # a send passes on, and the class of the receiver may be a library's,
    # whose stores have any name, so a send that passes a value counts.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def mutating_send?(call)
      return false unless SENDS.include?(call.name)

      given = call.arguments&.arguments || []
      literal = CollectionFlow.literal_name(given.first)
      literal.nil? || MUTATORS.include?(literal) || given.size > 1 || !call.block.nil?
    end

    # Whether a call hands its receiver to a block that gives it no name of
    # its own: `instance_eval` as self, and `tap` as `it`, to several
    # parameters, or to a block given by name, whose name says what it does.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def takes_whole?(call)
      block = call.block or return false
      return true if %i[instance_eval instance_exec].include?(call.name)
      return false unless %i[tap then yield_self].include?(call.name) && yielded(block).nil?

      block.is_a?(Prism::BlockArgumentNode) ? !PLACE_READS.include?(CollectionFlow.literal_name(block.expression)) : block_names(block).any?
    end

    # @rbs block: Prism::Node
    #: (Prism::Node) -> Symbol?
    def yielded(block)
      return unless block.is_a?(Prism::BlockNode)

      params = block.parameters
      return :_1 if params.is_a?(Prism::NumberedParametersNode)
      return unless params.is_a?(Prism::BlockParametersNode)

      args = params.parameters
      return unless args && args.compact_child_nodes.one?

      arg = args.requireds.first
      arg.name if arg.is_a?(Prism::RequiredParameterNode)
    end

    # @rbs call: Prism::CallNode
    # @rbs params: Prism::ParametersNode
    #: (Prism::CallNode, Prism::ParametersNode) -> Array[[String, Prism::Node]]
    def bindings(call, params)
      pairs = [] #: Array[[String, Prism::Node]]
      call.arguments&.arguments&.each_with_index do |actual, i|
        if actual.is_a?(Prism::KeywordHashNode)
          actual.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)

            key = pair.key.unescaped
            pairs << ["#{call.name}:#{key}", pair.value] if params.keywords.any? { _1.name.to_s == key }
          end
        else
          formal = params.requireds[i]
          pairs << ["#{call.name}:#{formal.name}", actual] if formal.is_a?(Prism::RequiredParameterNode)
        end
      end
      pairs
    end

    # @rbs method: Symbol
    # @rbs node: Prism::Node?
    #: (Symbol, Prism::Node?) -> String?
    def reference(method, node)
      case node
      when Prism::LocalVariableReadNode then "#{method}:#{node.name}"
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableWriteNode then node.name.to_s
      when Prism::CallNode
        return if @apiece.include?(node)

        # A send can return its receiver even through an unknown wrapper.
        # Follow that possible alias until a disjoint result is proved.
        # `Array(x)` is no name: what it is given counts as handed on.
        return if CONVERSIONS.include?(node.name) && !@code.defines?(node.name)

        if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          # `instance_variable_set(:@rows, list)` gives the list back, and
          # `instance_variable_get(:@rows)` gives it again.
          (CollectionFlow.literal_name(node.arguments&.arguments&.first) if BY_NAME.include?(node.name))&.to_s || node.name.to_s
        else
          reference(method, node.receiver)
        end
      end
    end

    # Only a prefix of distinct assignments to fresh locals, before any
    # branch or call. A hash with any other value is still uncertain.
    # @rbs fn: Prism::DefNode
    #: (Prism::DefNode) -> void
    def literals(fn)
      body = fn.body
      return unless body.is_a?(Prism::StatementsNode) && !fn.parameters

      names = Set.new #: Set[Symbol]
      body.body.each do |step|
        return unless step.is_a?(Prism::LocalVariableWriteNode) && !names.include?(step.name)

        value = step.value
        if value.is_a?(Prism::HashNode)
          call = body.body.last
          return unless body.body[-2].equal?(step) && call.is_a?(Prism::CallNode) && !call.receiver && !call.block

          args = call.arguments
          return unless args && args.arguments.one?

          actual = args.arguments.first
          return unless actual.is_a?(Prism::LocalVariableReadNode) && actual.name == step.name
          known = value.elements.all? do |pair|
            pair.is_a?(Prism::AssocNode) && %i[symbol_node string_node].include?(pair.key.type) &&
              (scalar?(pair.value) || (pair.value.is_a?(Prism::LocalVariableReadNode) && names.include?(pair.value.name)))
          end
          @literal << value if known
          return
        end
        return unless scalar?(value)

        names << step.name
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def scalar?(node)
      %i[integer_node float_node symbol_node string_node true_node false_node nil_node].include?(node.type)
    end

    # An untyped value can disappear from the inferred union of a hash.
    # Preserve unrelated arguments and independently typed scalar literals.
    # @rbs path: String
    # @rbs nodes: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> void
    def hashes(path, nodes)
      sources = Set.new #: Set[Symbol]
      locals = nodes.filter_map { _1 if _1.is_a?(Prism::LocalVariableWriteNode) }
      loop do
        size = sources.size
        locals.each { sources << _1.name if uncertain?(_1.value, sources) }
        break if size == sources.size
      end
      nodes.each do |node|
        next unless node.is_a?(Prism::CallNode)

        node.arguments&.arguments&.each_with_index do |arg, index|
          if arg.is_a?(Prism::KeywordHashNode)
            arg.elements.each do |pair|
              next unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)

              @keys << [path, node.location.start_line, node.name.to_s, pair.key.unescaped] if uncertain?(pair.value, sources)
            end
          end
          @hashes << [path, node.location.start_line, node.name.to_s, index] if uncertain?(arg, sources)
        end
      end
    end

    # @rbs node: Prism::Node
    # @rbs sources: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> bool
    def uncertain?(node, sources)
      case node
      when Prism::LocalVariableReadNode then sources.include?(node.name)
      when Prism::HashNode
        !@literal.include?(node) && node.elements.any? do |pair|
          !pair.is_a?(Prism::AssocNode) || !%i[symbol_node string_node].include?(pair.key.type) ||
            !scalar?(pair.value)
        end
      else false
      end
    end

    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> Parameters::Call
    def arguments(call)
      return call if @hashes.empty? && @keys.empty?

      args = call.arguments.each_with_index.map do |pair, i|
        if @hashes.include?([call.path, call.line, call.name, i])
          [pair[0], "untyped"] #: [String, String]
        else
          pair
        end
      end
      keywords = call.keywords.dup
      call.keywords.each_key do |key|
        keywords[key] = "untyped" if @keys.include?([call.path, call.line, call.name, key])
      end
      call.with(arguments: args, keywords: keywords)
    end
  end
end
