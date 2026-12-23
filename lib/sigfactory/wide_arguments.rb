# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"
require_relative "registry"
require_relative "signatures"

module Sigfactory
  # The arguments whose type is only wider than what a call takes, so the
  # value may be one that it takes: a Hash with symbol keys from a variable,
  # as in `Customer.create!(attributes)`, whose type holds no names, a list
  # of them for a bulk create, a String or a Symbol for the names of an enum
  # or a direction, and `order(column => :desc)`. The signatures name the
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

    # The calls that give the names their receiver holds, and a change that
    # may take a name out of a Hash or give a String another text.
    SAME = %i[compact dup clone freeze to_h to_s to_sym symbolize_keys itself].freeze #: Array[Symbol]
    MERGES = %i[merge reverse_merge with_defaults].freeze #: Array[Symbol]
    CHANGES = /!\z|\A(?:delete|delete_if|keep_if|shift|clear|replace|concat|<<|insert|prepend|\[\]=)\z/ #: Regexp

    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @programs: Hash[String, Prism::Node]
    # @rbs @writers: Set[String]?

    # text gives the text of a file by its path from the root.
    # @rbs facts: Facts
    # @rbs &text: (String) -> String?
    #: (Facts) { (String) -> String? } -> void
    def initialize(facts, &text)
      @facts = facts
      @text = text
      @programs = {}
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
        return queried(diagnostic, call, taken, receiver) if taken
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
      when :attributes then Signatures.assignments(model).tap { |names| writers.each { names[_1] ||= "untyped" } }
      when :column_values then Signatures.column_values(model, @facts)
      when :columns
        return unless entry.directions

        columns = Signatures.queried(model).to_h { [_1.name, Signatures::DIRECTION] }
        Signatures.tables(model, @facts).each { columns[_1] ||= "untyped" }
        columns
      end
    end

    # Each name that some class or module of the app has a writer for: Rails
    # hands a key to the writer of its name, and which class a writer reaches
    # is not asked.
    #: () -> Set[String]
    def writers
      @writers ||= (@facts.namespaces.flat_map { _1.defined_methods + _1.generated_methods } + @facts.models.flat_map(&:generated_methods))
                   .filter_map { _1.name[/\A(\w+)=\z/, 1] }.concat(@facts.models.flat_map(&:accessors)).to_set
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
      return same unless given && given.size == 1

      written = given.fetch(0)
      return pairs(diagnostic, call, taken, written, path) if written.is_a?(Prism::KeywordHashNode) || written.is_a?(Prism::HashNode)

      argument = call.arguments.first
      return same unless argument && argument.keyword.nil? && argument.symbol.nil?

      value = hash_value(argument.type, call.method, receiver) or return same
      wrong = wrong_keys(keys(written, path), value, taken, argument)
      wrong.empty? ? nil : [diagnostic, call.with(arguments: wrong)]
    end

    # The keys that the text shows in the Hash and the call does not take, or
    # takes with no value of the Hash's type, as keywords of the call.
    # @rbs found: Hash[String, bool]
    # @rbs value: String
    # @rbs taken: Hash[String, String]
    # @rbs argument: Argument
    #: (Hash[String, bool], String, Hash[String, String], Argument) -> Array[Argument]
    def wrong_keys(found, value, taken, argument)
      found.filter_map do |name, typed|
        accepted = taken[name]
        next if accepted && (!typed || Diagnosis.members(Diagnosis.saved(value)).any? { fit(_1, accepted) })

        Argument.new(keyword: name, symbol: nil, type: value, at: argument.value_at, value_at: argument.value_at, inside: [])
      end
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

      wide = written.elements.zip(kinds).filter_map { |pair, kind| pair.key.unescaped if kind == :wide && pair.is_a?(Prism::AssocNode) && (_ = pair.key).is_a?(Prism::SymbolNode) }
      [diagnostic, call.with(arguments: call.arguments.reject { wide.include?(_1.keyword) })]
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
      return computed(diagnostic, key, pair.value, taken, path) unless key.is_a?(Prism::SymbolNode)

      argument = call.arguments.find { _1.keyword == key.unescaped }
      accepted = taken[key.unescaped.to_s]
      kind(argument.type, accepted, pair.value, path) if argument && accepted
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
      return if names(key, path).any? { !taken.key?(_1) && !_1.include?(".") }

      refused = MISMATCH.match(diagnostic.message)&.[](1) if place(value) == [diagnostic.line, diagnostic.column]
      written = value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::StringNode)
      type = refused || (written ? "::Symbol" : nil) or return
      kind(type, Signatures::DIRECTION, value, path) && :wide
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

      kind(type, accepted, path.fetch(-1), path) == :wide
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
    # @rbs value: Prism::Node
    # @rbs path: Array[Prism::Node]
    #: (String, String, Prism::Node, Array[Prism::Node]) -> Symbol?
    def kind(type, accepted, value, path)
      found = Diagnosis.members(Diagnosis.saved(type)).map { fit(_1, accepted) }
      return unless found.all?
      return :sure unless found.include?(:wide)

      known = literals(accepted)
      :wide if names(value, path).all? { known.include?(_1) }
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

    # The symbol keys that the text shows in a Hash, or in the Hashes of a
    # list, each with whether the Hash's type is the type of its value: of a
    # Hash with several keys it is the union, which leaves out an untyped one.
    # @rbs node: Prism::Node?
    # @rbs path: Array[Prism::Node]
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Array[Prism::Node], ?Array[Symbol]) -> Hash[String, bool]
    def keys(node, path, seen = [])
      found = {} #: Hash[String, bool]
      sources(node, path, seen).each do |source, known|
        case source
        when Prism::HashNode, Prism::KeywordHashNode
          source.elements.each { |pair| found[(_ = pair.key).unescaped] = source.elements.size == 1 if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) }
        when Prism::ArrayNode then source.elements.each { found.update(keys(_1, path, known)) }
        when Prism::CallNode then found.update(called(source, path, known))
        end
      end
      found
    end

    # The keys of a call that adds some to its receiver's, and of a `map`
    # whose block ends in a Hash. `list[:name] = value` counts with no type.
    # @rbs node: Prism::CallNode
    # @rbs path: Array[Prism::Node]
    # @rbs seen: Array[Symbol]
    #: (Prism::CallNode, Array[Prism::Node], Array[Symbol]) -> Hash[String, bool]
    def called(node, path, seen)
      given = node.arguments&.arguments || []
      found = {} #: Hash[String, bool]
      if MERGES.include?(node.name)
        [node.receiver, *given].each { found.update(keys(_1, path, seen)) }
      elsif node.name == :[]= && given.first.is_a?(Prism::SymbolNode)
        found[(_ = given.first).unescaped] = false
      elsif %i[map collect].include?(node.name) && node.block.is_a?(Prism::BlockNode)
        body = (_ = node.block).body
        found.update(keys(body.body.last, path, seen)) if body.is_a?(Prism::StatementsNode)
      end
      found
    end

    # The names that the text shows a String or a Symbol, or a list of them,
    # may be.
    # @rbs node: Prism::Node?
    # @rbs path: Array[Prism::Node]
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Array[Prism::Node], ?Array[Symbol]) -> Array[String]
    def names(node, path, seen = [])
      sources(node, path, seen).flat_map do |source, known|
        case source
        when Prism::StringNode, Prism::SymbolNode then [source.unescaped.to_s]
        when Prism::ArrayNode then source.elements.flat_map { names(_1, path, known) }
        else [] #: Array[String]
        end
      end
    end

    # The expressions a value may come from, each with the locals already
    # followed: through parentheses, branches, a call that keeps the value, a
    # local with each of its writes, and a constant of the same file. A local
    # that some call may change shows nothing.
    # @rbs node: Prism::Node?
    # @rbs path: Array[Prism::Node]
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Array[Prism::Node], Array[Symbol]) -> Array[[Prism::Node, Array[Symbol]]]
    def sources(node, path, seen)
      known = seen
      from = case node
      when nil then return []
      when Prism::ParenthesesNode then [node.body]
      when Prism::StatementsNode then [node.body.last]
      when Prism::IfNode then [node.statements, node.subsequent]
      when Prism::UnlessNode then [node.statements, node.else_clause]
      when Prism::ElseNode then [node.statements]
      when Prism::OrNode then [node.left, node.right]
      when Prism::ConstantReadNode, Prism::LocalVariableReadNode
        return [] if seen.include?(node.name)

        known = seen + [node.name]
        node.is_a?(Prism::ConstantReadNode) ? constant(node.name, path) : local(node.name, path)
      when Prism::CallNode
        return [[node, seen]] unless SAME.include?(node.name) && node.block.nil?

        [node.receiver]
      else return [[node, seen]]
      end #: Array[Prism::Node?]
      from.flat_map { sources(_1, path, known) }
    end

    # What the file writes to a constant of the name.
    # @rbs name: Symbol
    # @rbs path: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Array[Prism::Node]
    def constant(name, path) = nodes_of(path.fetch(0)).select { _1.is_a?(Prism::ConstantWriteNode) && _1.name == name }.map { (_ = _1).value }

    # What is written to a local in its scope, and each `local[key] = value`.
    # @rbs name: Symbol
    # @rbs path: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> Array[Prism::Node]
    def local(name, path)
      scope = path.reverse.find { SCOPES.include?(_1.class) } or return []
      nodes = nodes_of(scope)
      calls = nodes.select { _1.is_a?(Prism::CallNode) && (read = _1.receiver).is_a?(Prism::LocalVariableReadNode) && read.name == name }
      added, others = calls.partition { (_ = _1).name == :[]= }
      return [] if others.any? { CHANGES.match?((_ = _1).name) }

      nodes.select { _1.is_a?(Prism::LocalVariableWriteNode) && _1.name == name }.map { (_ = _1).value } + added
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def nodes_of(node) = [node, *node.compact_child_nodes.flat_map { nodes_of(_1) }]

    # @rbs path: String
    #: (String) -> Prism::Node
    def program(path) = @programs[path] ||= Prism.parse(@text.call(path) || "").value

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
