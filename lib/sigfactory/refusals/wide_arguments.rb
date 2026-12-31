# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../facts"
require_relative "../redefined"
require_relative "../closed_world"
require_relative "../registry"
require_relative "shown_values"
require_relative "../signatures"
require_relative "../trees"

module Sigfactory
  # The arguments whose type is only wider than what a call takes, so the
  # value may be one that it takes: a Hash with symbol keys from a variable,
  # as in `Customer.create!(attributes)`, whose type holds no names, a list
  # of them for a bulk create, a String or a Symbol for the names of an enum
  # or a direction, `order(column => :desc)`, and a list of records in the
  # place of their ids, as in `Order.where(id: [first, second])`, or one of them
  # alone, `Order.where(id: Order.first)`, which Rails asks for the id. The signatures name the
  # keys and the values, and an overload that took any Hash with symbol keys
  # would take a misspelled keyword too, so the refusal is left out here.
  #
  # A refusal stays where the text shows a value that the call does not take:
  # a key or a name written in the literal that the argument comes from,
  # through a local, a merge, or a branch. It then says that name. It also
  # stays where another argument of the call is wrong, or may be.
  #
  # It is pure: a diagnostic with its call, the text of a file, and the
  # facts in. It knows Prism and nothing of Steep or files.
  class WideArguments
    # What the checker says of an argument that no overload takes.
    REFUSALS = %w[Ruby::UnresolvedOverloading Ruby::ArgumentTypeMismatch].freeze #: Array[String]
    MISMATCH = /\ACannot pass a value of type `(.+)` as an argument of type `(.+)`\z/m #: Regexp

    # The methods that take a list of Hashes, one a record. `new` on the
    # class takes one Hash alone.
    LISTS = %w[create create!].freeze #: Array[String]
    RELATION_LISTS = %w[build new].freeze #: Array[String]

    # The methods whose keywords go to Active Record's PredicateBuilder#build,
    # which takes `value.id` of a value that has one. One that may write a row
    # with the same keywords gives the column the record, which casts to nil.
    ASKING = %w[where not rewhere find_by find_by! exists? destroy_by delete_by].freeze #: Array[String]

    # A value of Ruby's own that has no class below it.
    PLAIN = /\A(?:nil|bool|true|false|-?\d+|"[^"]*"|:\w+[?!]?|::(?:String|Symbol|Integer|Float))\z/ #: Regexp

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @ids: ^() -> bool
    # @rbs @programs: Hash[String, Prism::Node]
    # @rbs @writers: Hash[String, Array[String]]?
    # @rbs @listed: Hash[String, String]

    # Whether no text gives a record another `id` than the value of the key
    # that the booted app showed: none may define the method, on any class,
    # and none names a `primary_key`, but for the schema and the migrations,
    # since a model or an association may take another one later. The boot ran
    # an `attribute :id` in the body of a class, which types the key.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.plain_ids?(texts)
      return false if texts.any? { |path, text| !path.start_with?("db/") && text.include?("primary_key") }

      Redefined.definitions(texts).none? do |one|
        next false if one.label == "attribute" && one.settled

        %w[id respond_to?].any? { ClosedWorld.gives?(one, _1) } || (one.names.nil? && Redefined::NAMED_DEFINERS.include?(one.label.to_sym))
      end
    end

    # text gives the text of a file by its path from the root, and ids says
    # whether `id` of each record is the value of its key, as Rails makes it.
    # @rbs facts: Facts
    # @rbs ids: ^() -> bool
    # @rbs &text: (String) -> String?
    #: (Facts, ?ids: ^() -> bool) { (String) -> String? } -> void
    def initialize(facts, ids: -> { false }, &text)
      @facts = facts
      @ids = ids
      @text = text
      @programs = {}
      @listed = {}
    end

    # The diagnostic with the call as it stands without the arguments that
    # are only wide, or nil where nothing else is wrong with it.
    # @rbs diagnostic: Diagnostic
    # @rbs call: (Call | Read)?
    #: (Diagnostic, (Call | Read)?) -> [Diagnostic, (Call | Read)?]?
    def settle(diagnostic, call)
      return [diagnostic, call] unless REFUSALS.include?(diagnostic.id)

      if call.is_a?(Call)
        model, receiver = Diagnosis.receiver_of(call.receiver, @facts)
        entry = Registry.find(call.method, receiver) if model && receiver
        taken = model && entry && taken(model, entry)
        if taken
          @listed = model && entry&.kind == :conditions ? listed(model) : {}
          return queried(diagnostic, call, taken, receiver)
        end
      end
      named?(diagnostic) ? nil : [diagnostic, call]
    end

    private

    # What the method takes under each key, or nil for a method that takes
    # no keys the facts name.
    # @rbs model: Facts::Model
    # @rbs entry: Registry::Entry
    #: (Facts::Model, Registry::Entry) -> Hash[String, String]?
    def taken(model, entry)
      case entry.kind
      when :conditions then Signatures.conditions(model, @facts)
      when :attributes
        names = Signatures.assignments(model)
        writers(model).each { names[_1] ||= "untyped" }
        # A record typed as its parent can already be an instance of
        # a subclass, or Rails can select one from a scope or default.
        # Preserve the previous allowance for plain descendant keys and store accessors.
        @facts.models.each do |child|
          next if child.name == model.name || !kin?(child.name, model.name)

          writers(child).each { |writer| names[writer] ||= "untyped" if writer.match?(/\A\w+\z/) || child.accessors.include?(writer) }
        end
        names
      when :column_values then Signatures.column_values(model, @facts)
      when :columns
        return unless entry.directions

        columns = Signatures.queried(model).to_h { [_1.name, Signatures::DIRECTION] }
        Signatures.tables(model, @facts).each { columns[_1] ||= "untyped" }
        columns
      end
    end

    # Look up instance setters in dispatch order. A private override
    # stops the search even if an included module has a public writer.
    # @rbs model: Facts::Model
    #: (Facts::Model) -> Array[String]
    def writers(model)
      cache = @writers ||= {} #: Hash[String, Array[String]]
      cache[model.name] ||= begin
        answered = {} #: Hash[String, bool]
        dynamic = false
        owners = writer_owners(model.name, Set.new)
        owners.each do |name|
          one = @facts.namespace(name)
          record = @facts.model(name)
          methods = (one&.defined_methods || []) + (record&.generated_methods || []) + (one&.generated_methods || [])
          dynamic = true if methods.any? do |method|
            %w[initialize new build create create! update update! public_send send __send__ respond_to? respond_to_missing?
                                     method_missing attribute_writer_missing assign_attributes attributes= _assign_attributes
                                     _assign_attribute assign_nested_parameter_attributes assign_multiparameter_attributes
                                     sanitize_for_mass_assignment].include?(method.name)
          end
          methods.each do |method|
            next if method.singleton || !method.name.end_with?("=")

            key = method.name.delete_suffix("=")
            # A module's methods do not establish that the receiver
            # kept them. Do not extend the inherited set beyond plain
            # names without a setter recorded on the model itself.
            next if name != model.name && !key.match?(/\A\w+\z/)

            answered[key] = !Diagnosis.assignment_writer(method).nil? unless answered.key?(key)
          end
          # Reflection omits some store methods such as _code=.
          record&.accessors&.each { |key| answered[key] = true unless key.include?("(") || answered.key?(key) }
        end
        # A missing writer hook can forward even to private or class
        # methods. Preserve prior candidates for these receivers.
        if dynamic
          @facts.namespaces.each do |target|
            next if @facts.model(target.name) && !owners.include?(target.name)

            (target.defined_methods + target.generated_methods).each do |method|
              key = method.name[/\A(\w+)=\z/, 1]
              answered[key] = true if key
            end
          end
          owners.each do |name|
            @facts.model(name)&.accessors&.each { |key| answered[key] = true }
            @facts.model(name)&.generated_methods&.each do |method|
              key = method.name[/\A(\w+)=\z/, 1]
              answered[key] = true if key
            end
          end
        end
        # An instance can acquire a module after initialization. Its
        # singleton ancestors are not in the model's recorded chain.
        @facts.namespaces.each do |target|
          next unless target.kind == "module" && !owners.include?(target.name)

          (target.defined_methods + target.generated_methods).each do |method|
            key = Diagnosis.assignment_writer(method)
            answered[key] = true if key && key.match?(/\A\w+\z/) && !answered.key?(key)
          end
        end
        # Rails groups parts and can send them to a framework writer
        # outside the recorded model. Keep previously known store keys.
        owners.each do |name|
          @facts.model(name)&.accessors&.each { |key| answered[key] = true if key.include?("(") }
        end
        answered.filter_map { |key, valid| key if valid }
      end
    end

    # @rbs name: String
    # @rbs seen: Set[String]
    #: (String, Set[String]) -> Array[String]
    def writer_owners(name, seen)
      return [] unless seen.add?(name)

      one = @facts.namespace(name) or return [name]
      # Ruby adds each later include ahead of earlier ones without
      # moving ancestors already in the chain.
      # A prepend can insert a module ahead of the class even when
      # that module was included behind it.
      prepended = seen.dup
      parent = one.superclass
      after = parent ? writer_owners(parent, seen) : [] #: Array[String]
      one.includes.each { |mod| after.unshift(*writer_owners(mod, seen)) }
      after.unshift(name)
      one.prepends.each { |mod| after.unshift(*writer_owners(mod, prepended)) }
      after
    end

    # Whether the class is the other one or descends from it.
    # @rbs name: String?
    # @rbs other: String
    #: (String?, String) -> bool
    def kin?(name, other)
      return false unless name

      name == other || kin?(@facts.namespace(name)&.superclass, other)
    end

    # @rbs diagnostic: Diagnostic
    # @rbs call: Call
    # @rbs taken: Hash[String, String]
    # @rbs receiver: Symbol?
    #: (Diagnostic, Call, Hash[String, String], Symbol?) -> [Diagnostic, (Call | Read)?]?
    def queried(diagnostic, call, taken, receiver)
      same = [diagnostic, call] #: [Diagnostic, (Call | Read)?]
      at = call.arguments.first&.at || [diagnostic.line, diagnostic.column]
      path = call_at(program(diagnostic.path), call.method, at) or return same
      node = path.last
      given = node.is_a?(Prism::CallNode) ? node.arguments&.arguments : nil
      return same unless given && (given.size == 1 || (taken.value?(Signatures::DIRECTION) && given[0...-1].to_a.all? { _1.is_a?(Prism::SymbolNode) && taken.key?(_1.unescaped) }))

      written = given.fetch(-1)
      return pairs(diagnostic, call, taken, written, [*path, *[(_ = node).arguments, written]]) if written.is_a?(Prism::KeywordHashNode) || written.is_a?(Prism::HashNode)

      argument = call.arguments.last
      return same unless argument && argument.keyword.nil? && argument.symbol.nil?

      value = hash_value(argument.type, call.method, receiver) or return same
      shown = shown([*path, *[(_ = node).arguments, written]], node)
      return same if shown.shared

      wrong = shown.keys.select { |name, one| (accepted = taken[name]).nil? || !holds?(one, accepted) }
      return if wrong.empty? && fits?(shown, value, taken)
      return same if wrong.empty? && shown.keys.size > 1

      wrong = shown.keys if wrong.empty?
      written = wrong.map { |name, one| Argument.new(keyword: name, symbol: nil, type: type_of(one, value), at: argument.value_at, value_at: argument.value_at, inside: []) }
      [diagnostic, call.with(arguments: written)]
    end

    # What the text shows of the value at the end of the path. The call it
    # is given to reads it, and so does a call of a model's class that takes
    # keys the facts name.
    # @rbs path: Array[Prism::Node]
    # @rbs asked: Prism::Node?
    #: (Array[Prism::Node], ?Prism::Node?) -> ShownValues::Shown
    def shown(path, asked = path.reverse.find { _1.is_a?(Prism::CallNode) && !_1.equal?(path.last) })
      ShownValues.of(path) { |call| call.equal?(asked) || reads?(call) }
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def reads?(call)
      receiver = call.receiver
      return false unless receiver.is_a?(Prism::ConstantReadNode)

      model = @facts.model(receiver.name.to_s)
      entry = Registry.find(call.name.to_s, :class) if model
      !entry.nil? && !model.nil? && !taken(model, entry).nil?
    end

    # Whether what the text shows of a value may go where the type is taken:
    # not nil where none is, and no name where names are listed or no text is.
    # @rbs shown: ShownValues::Shown
    # @rbs accepted: String
    #: (ShownValues::Shown, String) -> bool
    def holds?(shown, accepted)
      return !fit("nil", accepted).nil? if shown == ShownValues::NOTHING
      return true if shown.names.empty? || accepted.match?(/\buntyped\b|::(?:String|Symbol)\b/)

      shown.names.all? { literals(accepted).include?(_1) }
    end

    # The type to name for a value that a key does not take.
    # @rbs shown: ShownValues::Shown
    # @rbs value: String
    #: (ShownValues::Shown, String) -> String
    def type_of(shown, value)
      return "nil" if shown == ShownValues::NOTHING
      return value if shown.names.empty?

      Diagnosis.members(value).find { %w[::String ::Symbol].include?(_1) } || value
    end

    # Whether each type that the Hash's value has may be the value of a key
    # that the text shows. A key that the text does not show may hold any.
    # @rbs shown: ShownValues::Shown
    # @rbs value: String
    # @rbs taken: Hash[String, String]
    #: (ShownValues::Shown, String, Hash[String, String]) -> bool
    def fits?(shown, value, taken)
      return true if !shown.whole || shown.keys.empty?

      accepted = shown.keys.keys.map { taken.fetch(_1) }
      Diagnosis.members(Diagnosis.saved(value)).all? { |member| !settled?(member) || accepted.any? { fit(member, _1) || record?(member, _1) } }
    end

    # Whether the member of a type is one whose text says which types take
    # it: a value of Ruby's own that spells itself, or a record of a model.
    # `self` and a class that the facts do not hold may descend from any.
    # @rbs member: String
    #: (String) -> bool
    def settled?(member) = PLAIN.match?(member) || !@facts.model(member.delete_prefix("::")).nil?

    # @rbs member: String
    # @rbs accepted: String
    #: (String, String) -> bool
    def record?(member, accepted)
      Diagnosis.members(accepted).any? { kin?(member.delete_prefix("::"), _1.delete_prefix("::")) }
    end

    # A call with its keys written out: the arguments that are only wide are
    # left out, and the refusal goes where each other one is sure to fit.
    # @rbs diagnostic: Diagnostic
    # @rbs call: Call
    # @rbs taken: Hash[String, String]
    # @rbs written: Prism::KeywordHashNode | Prism::HashNode
    # @rbs path: Array[Prism::Node]
    #: (Diagnostic, Call, Hash[String, String], Prism::KeywordHashNode | Prism::HashNode, Array[Prism::Node]) -> [Diagnostic, (Call | Read)?]?
    def pairs(diagnostic, call, taken, written, path)
      kinds = written.elements.map { _1.is_a?(Prism::AssocNode) ? pair(diagnostic, call, taken, _1, path) : nil }
      return if kinds.all? && kinds.include?(:wide)

      # A key that a writer of the app takes is no column, and nothing is wrong
      # with it, so the sentence is about the key that is.
      wide = written.elements.zip(kinds).filter_map do |pair, kind|
        next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

        key.unescaped if kind == :wide || (kind == :sure && kinds.include?(nil) && taken[key.unescaped.to_s] == "untyped")
      end
      [diagnostic, call.with(arguments: call.arguments.reject { wide.include?(_1.keyword) })]
    end

    # ImmutableString#serialize passes a Symbol's name to the database.
    # A write can expose the Symbol itself through before_type_cast.
    # @rbs call: Call
    # @rbs name: String
    #: (Call, String) -> bool
    def string_predicate?(call, name)
      return false unless %w[where not].include?(call.method)

      model, receiver = Diagnosis.receiver_of(call.receiver, @facts)
      return false unless model && receiver && Registry.find(call.method, receiver)&.kind == :conditions

      model.attributes.any? do |column|
        column.name == name && column.writes == "::String" &&
          %w[ActiveModel::Type::String ActiveModel::Type::ImmutableString].include?(column.type)
      end
    end

    # How one pair stands to what the call takes under its key.
    # @rbs diagnostic: Diagnostic
    # @rbs call: Call
    # @rbs taken: Hash[String, String]
    # @rbs pair: Prism::AssocNode
    # @rbs path: Array[Prism::Node]
    #: (Diagnostic, Call, Hash[String, String], Prism::AssocNode, Array[Prism::Node]) -> Symbol?
    def pair(diagnostic, call, taken, pair, path)
      key = pair.key
      path += [pair]
      return computed(diagnostic, key, pair.value, taken, path) unless key.is_a?(Prism::SymbolNode)

      argument = call.arguments.find { _1.keyword == key.unescaped }
      return :wide if argument&.type == "::Symbol" && taken.key?(key.unescaped.to_s) && string_predicate?(call, key.unescaped.to_s)

      accepted = taken[key.unescaped.to_s]
      return unless argument && accepted

      kind(argument.type, accepted, path + [pair.value]) || (:wide if records?(argument.type, accepted, key.unescaped.to_s, ASKING.include?(call.method)))
    end

    # The model whose id each column of the model holds.
    # @rbs model: Facts::Model
    #: (Facts::Model) -> Hash[String, String]
    def listed(model)
      found = {} #: Hash[String, String]
      model.associations.each do |one|
        key = one.foreign_key
        found[key] = one.model.to_s if one.macro == "belongs_to" && one.model && !one.polymorphic && key.is_a?(String)
      end
      key = model.primary_key
      found[key] = model.name if key.is_a?(String)
      found
    end

    # Whether the type is a list of records whose id the column holds, beside
    # values that it takes, or one such record where the call only asks. One
    # of another model has the id of another table.
    # @rbs type: String
    # @rbs accepted: String
    # @rbs name: String
    # @rbs asking: bool
    #: (String, String, String, bool) -> bool
    def records?(type, accepted, name, asking)
      model = @listed[name] or return false
      held = type[/\A::Array\[(.+)\]\z/m, 1]
      return alone?(type, accepted, model) if held.nil? && asking
      return false unless held

      Diagnosis.members(Diagnosis.saved(held)).all? { |one| fit(one, accepted) == :sure || kin?(one.delete_prefix("::"), model) }
    end

    # Whether the type is one record of the model, or a value the column takes
    # in its place. The row may be of a model below, so each must read its id
    # as Rails makes it.
    # @rbs type: String
    # @rbs accepted: String
    # @rbs model: String
    #: (String, String, String) -> bool
    def alone?(type, accepted, model)
      return false unless Diagnosis.members(type).all? { |one| fit(one, accepted) == :sure || kin?(one.delete_prefix("::"), model) }

      @facts.models.all? { |one| !kin?(one.name, model) || (one.primary_key == "id" && !Signatures.own_names(@facts, one).intersect?(%w[id respond_to?].to_set)) } && @ids.call
    end

    # `column => :desc`: a key that code computes may name a column. The call
    # has no type for the value, so the text or the refusal must show it.
    # @rbs diagnostic: Diagnostic
    # @rbs key: Prism::Node
    # @rbs value: Prism::Node
    # @rbs taken: Hash[String, String]
    # @rbs path: Array[Prism::Node]
    #: (Diagnostic, Prism::Node, Prism::Node, Hash[String, String], Array[Prism::Node]) -> Symbol?
    def computed(diagnostic, key, value, taken, path)
      return unless taken.value?(Signatures::DIRECTION)
      name = shown(path + [key])
      return if name.shared || name.names.any? { !taken.key?(_1) && !_1.include?(".") }

      refused = MISMATCH.match(diagnostic.message)&.[](1) if place(value) == [diagnostic.line, diagnostic.column]
      written = value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::StringNode)
      type = refused || (written ? "::Symbol" : nil) or return
      kind(type, Signatures::DIRECTION, path + [value]) && :wide
    end

    # A refusal that names one argument and the type it goes to, as a writer
    # of an enum's column gives it: `order.status = text`. The method is one
    # that takes the names of a column whose name it holds: a signature that
    # the app wrote by hand says what its author wants, and stands.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def named?(diagnostic)
      type, accepted = MISMATCH.match(diagnostic.message)&.captures
      return false unless type && accepted

      path = value_at(program(diagnostic.path), [diagnostic.line, diagnostic.column]) or return false
      called = path.reverse.find { _1.is_a?(Prism::CallNode) && !_1.equal?(path.last) }
      return false unless called.is_a?(Prism::CallNode) && enum?(called.name.to_s, literals(accepted))

      kind(type, accepted, path) == :wide
    end

    # @rbs method: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> bool
    def enum?(method, names)
      names.any? && @facts.models.any? { |model| Signatures.queried(model).any? { |column| method.include?(column.name) && literals(column.writes || "").sort == names.sort } }
    end

    # How a value stands to what a place takes: `:sure` where its type fits,
    # `:wide` where the type holds values that fit beside others and the text
    # shows none of the others, else nil.
    # @rbs type: String
    # @rbs accepted: String
    # @rbs path: Array[Prism::Node]
    #: (String, String, Array[Prism::Node]) -> Symbol?
    def kind(type, accepted, path)
      found = Diagnosis.members(Diagnosis.saved(type)).map { fit(_1, accepted) }
      return unless found.all?
      return :sure unless found.include?(:wide)

      known = literals(accepted)
      shown = shown(path)
      :wide if !shown.shared && shown.names.all? { known.include?(_1) }
    end

    # The same for one member of the value's type.
    # @rbs member: String
    # @rbs accepted: String
    #: (String, String) -> Symbol?
    def fit(member, accepted)
      takes = Diagnosis.members(accepted)
      return :sure if member == "untyped" || member == "bot" || takes.include?("untyped") || takes.include?(member)

      base = case member
      when /\A"/ then "::String"
      when /\A:(?!:)/ then "::Symbol"
      when /\A-?\d+\z/ then "::Integer"
      when "true", "false" then "bool"
      end
      return :sure if base && takes.include?(base)
      return :wide if (member == "::String" && takes.any? { _1.start_with?('"') }) || (member == "::Symbol" && takes.any? { _1.match?(/\A:(?!:)/) })

      kind, inner = member.match(/\A::(Array|Set|Range)\[(.+)\]\z/m)&.captures
      return unless kind && inner

      takes.filter_map { _1[/\A::#{kind}\[(.+)\]\z/m, 1] }.lazy.filter_map do |held|
        found = Diagnosis.members(inner).map { fit(_1, held) }
        (found.include?(:wide) ? :wide : :sure) if found.all?
      end.first
    end

    # The names that a type spells out, also in the lists it takes.
    # @rbs accepted: String
    #: (String) -> Array[String]
    def literals(accepted) = accepted.scan(/"([^"]*)"|(?<!:):(\w+[?!]?)/).map { |quoted, name| (quoted || name).to_s }

    # What a Hash with symbol keys holds, or a list of such Hashes where the
    # method takes one: nil for any other type.
    # @rbs type: String
    # @rbs method: String
    # @rbs receiver: Symbol?
    #: (String, String, Symbol?) -> String?
    def hash_value(type, method, receiver)
      listed = type[/\A::Array\[(.+)\]\z/m, 1]
      type = listed if listed && (LISTS.include?(method) || (RELATION_LISTS.include?(method) && receiver != :class))
      held = type[/\A::Hash\[(.+)\]\z/m, 1] or return
      comma = (0...held.size).find { held[_1] == "," && Diagnosis.balanced?(held[0..._1].to_s.tr("[{}]", "(())")) } or return
      keys = Diagnosis.members(held[0...comma].to_s)
      symbols, others = keys.partition { _1.match?(/\A:(?!:)|\A::Symbol\z/) }
      held[(comma + 1)..-1].to_s.strip if symbols.any? && others.all? { _1.match?(/\A"|\A::String\z/) }
    end

    # @rbs path: String
    #: (String) -> Prism::Node
    def program(path) = @programs[path] ||= Trees.parse(@text.call(path) || "").value

    # @rbs node: Prism::Node
    #: (Prism::Node) -> [Integer, Integer]
    def place(node) = [node.location.start_line, node.location.start_character_column]

    # The innermost call of the method whose arguments hold the place, after
    # the nodes around it.
    # @rbs node: Prism::Node
    # @rbs method: String
    # @rbs at: [Integer, Integer]
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, String, [Integer, Integer], ?Array[Prism::Node]) -> Array[Prism::Node]?
    def call_at(node, method, at, above = [])
      above += [node]
      inner = node.compact_child_nodes.lazy.filter_map { call_at(_1, method, at, above) }.first
      return inner if inner

      given = node.arguments&.location if node.is_a?(Prism::CallNode) && node.name.to_s == method
      return unless given

      starts = [given.start_line, given.start_character_column]
      ends = [given.end_line, given.end_character_column]
      above if (starts <=> at).to_i <= 0 && (at <=> ends).to_i.negative?
    end

    # The argument that starts at the place, after the nodes around it: the
    # outermost node there that a call is given.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, [Integer, Integer], ?Array[Prism::Node]) -> Array[Prism::Node]?
    def value_at(node, at, above = [])
      held = above.last
      above += [node]
      given = held.is_a?(Prism::ArgumentsNode) || (held.is_a?(Prism::AssocNode) && held.value.equal?(node))
      return above if given && place(node) == at && !node.is_a?(Prism::KeywordHashNode)

      node.compact_child_nodes.lazy.filter_map { value_at(_1, at, above) }.first
    end
  end
end
