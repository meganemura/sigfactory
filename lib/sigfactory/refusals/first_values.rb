# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../checker/implements"
require_relative "../doubts/local_notes"
require_relative "../trees"

module Sigfactory
  # Finds the refusals that hold a local to the value it was first given, a
  # hash or a list that the def then changes:
  #
  #     options = { limit: nil, title: "Orders" }
  #     options[:limit] = 3
  #     options[:limit] + 1
  #     options[:title].upcase
  #
  # and a local that a block, a loop, or a rescue writes again:
  #
  #     found = nil
  #     orders.each { |order| found = order if order.note }
  #     found&.total
  #
  # The checker gives the hash one type for all its values, `String?`, so it
  # refuses the 3, the `+`, and the `upcase` for the nil of another key. It
  # keeps `found` at nil, so it knows no call on it. Ruby takes each line.
  #
  # `written` gives the text with a note that says what the def shows. For a
  # hash, each key: the class of a value that is written out where nothing
  # gives the key another, what the checker said of the hash for a value that
  # is a call, and untyped for a key that a later line writes. A list that a
  # later line changes holds untyped elements. A local that is written again
  # may hold what the checker said of each of the values. It then says what
  # is left of its refusals, so `options[:title].upcsae`, `options.lenght`,
  # and `found.total` with no test of the nil stay.
  #
  # Only a local whose type no person wrote there, in a def of its own lines or
  # in a block outside every def, as `test "..." do` is, is read so. It is
  # pure: a text, the diagnostics, and what the checker said of each write of a
  # local in. It knows Prism and nothing of Steep or files.
  class FirstValues
    REFUSED = %w[Ruby::ArgumentTypeMismatch Ruby::NoMethod Ruby::UnresolvedOverloading].freeze #: Array[String]

    # The calls that change what a list holds, and a hash.
    GROWS = {
      Prism::ArrayNode => %i[<< []= append collect! concat fill insert map! prepend push replace unshift],
      Prism::HashNode => %i[[]= compare_by_identity default= default_proc= merge! replace store transform_keys! transform_values! update]
    }.freeze #: Hash[Class, Array[Symbol]]

    # What a value is that is written out, but for a list or a hash.
    PLAIN = {
      Prism::IntegerNode => "::Integer", Prism::FloatNode => "::Float", Prism::StringNode => "::String", Prism::InterpolatedStringNode => "::String",
      Prism::SymbolNode => "::Symbol", Prism::InterpolatedSymbolNode => "::Symbol", Prism::TrueNode => "bool", Prism::FalseNode => "bool", Prism::NilNode => "nil"
    }.freeze #: Hash[Class, String]

    # The operators that give a number for two numbers of a class, and a
    # string for two strings.
    SAME = { "::Integer" => %i[+ - *], "::Float" => %i[+ - *], "::String" => %i[+] }.freeze #: Hash[String, Array[Symbol]]

    ANYTHING = "untyped" #: String

    # The nodes in which the checker does not follow a write to the code
    # around them.
    AGAIN = [Prism::BlockNode, Prism::LambdaNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::BeginNode].freeze #: Array[Class]

    # A local's def or block, its name, the line of the note, the type it
    # gives, and the first line it speaks of: above it the checker's own type
    # held.
    Note = Data.define(
      :scope, #: Prism::DefNode | Prism::BlockNode
      :name, #: Symbol
      :line, #: Integer
      :type, #: String
      :from #: Integer
    )

    # @rbs @text: String
    # @rbs @lines: Array[String]
    # @rbs @types: Hash[[Integer, Integer], String]
    # @rbs @notes: Array[Note]

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = REFUSED.include?(diagnostic.id)

    # types gives the type of each write of a local, by its line and column.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    # @rbs types: Hash[[Integer, Integer], String]
    #: (String, Array[Diagnostic], Hash[[Integer, Integer], String]) -> void
    def initialize(text, refused, types)
      @text = text
      @lines = text.lines
      @types = types
      @notes = notes(refused.map(&:line).uniq)
    end

    # The text with its notes, or nil where there is none to give. No line
    # and no column moves.
    #: () -> String?
    def written
      return if @notes.empty?

      Implements.locals(@text, @notes.to_h { |note| [note.line, [note.name.to_s, note.type]] })
    end

    # The refusals that the checker takes back once it reads the notes:
    # before holds what it said of the file, and after of the written text. A
    # def with a refusal that only the written text has keeps all of its own.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, _1.column, _1.id] }
      left = after.to_set { [_1.line, _1.column, _1.id] }
      came = after.reject { known.include?([_1.line, _1.column, _1.id]) }.map(&:line)
      before.select do |row|
        next false if left.include?([row.line, row.column, row.id]) || !FirstValues.may?(row)

        noted(row).any? { |note| came.none? { within?(note.scope, _1) } }
      end
    end

    # Whether the refused line reads a local whose last value, as the lines run,
    # comes from a block, a loop, or a rescue in front of it. The checker still
    # speaks of an earlier value there. A read in front of that block, in it
    # ahead of the write, or behind another write is told right.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> bool
    def speaks?(row)
      noted(row).any? do |note|
        last = writes(note.scope).fetch(note.name, []).select { _1.location.end_line < row.line }.max_by { _1.location.start_offset } or next false
        !value(last).is_a?(Prism::NilNode) && arounds(note.scope, [last]).any? && arounds(note.scope, [last]).all? { _1.location.end_line < row.line }
      end
    end

    # Whether the refused line names a local that has a note.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> bool
    def names_one?(row) = @notes.any? { |note| within?(note.scope, row.line) && names?(row.line, note.name) }

    private

    # The notes on the locals that the refused line names, where the note may
    # say more than the checker did.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> Array[Note]
    def noted(row) = @notes.select { |note| row.line >= note.from && within?(note.scope, row.line) && names?(row.line, note.name) }

    # @rbs lines: Array[Integer]
    #: (Array[Integer]) -> Array[Note]
    def notes(lines)
      result = Trees.parse(@text)
      return [] unless result.success?

      found = [] #: Array[Note]
      scopes(result.value).each do |scope|
        asked = lines.select { within?(scope, _1) }
        next if asked.empty?

        given = writes(scope).filter_map do |name, nodes|
          named = asked.select { names?(_1, name) }
          next if named.empty?

          from = literal(nodes) ? scope.location.start_line : again(scope, nodes)
          next if from.nil? || named.none? { _1 >= from }

          type = literal(nodes) ? type_of(scope, nodes) : union(nodes)
          [name, type, from] if type
        end #: Array[[Symbol, String, Integer]]
        next if given.empty?

        LocalNotes.open_lines(scope, @lines).zip(given) { |line, one| found << Note.new(scope:, name: one[0], line:, type: one[1], from: one[2]) if one }
      end
      found
    end

    # The defs, and the blocks that stand in none: a def's own code gives the
    # locals of its blocks their values too.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::DefNode | Prism::BlockNode]
    def scopes(node)
      return [node].select(&:end_keyword_loc) if node.is_a?(Prism::DefNode)

      inner = node.compact_child_nodes.flat_map { scopes(_1) }
      node.is_a?(Prism::BlockNode) ? [node, *inner] : inner
    end

    # @rbs scope: Prism::DefNode | Prism::BlockNode
    # @rbs line: Integer
    #: (Prism::DefNode | Prism::BlockNode, Integer) -> bool
    def within?(scope, line) = line.between?(scope.location.start_line, scope.location.end_line)

    # @rbs line: Integer
    # @rbs name: Symbol
    #: (Integer, Symbol) -> bool
    def names?(line, name) = @lines[line - 1].to_s.match?(/(?<![\w@$:.])#{Regexp.escape(name.to_s)}(?![\w?!])/)

    # The writes of each local that a note can name, where the def's own
    # code gives it all its values and no person wrote its type. A block's
    # note names only the locals that begin in it.
    # @rbs scope: Prism::DefNode | Prism::BlockNode
    #: (Prism::DefNode | Prism::BlockNode) -> Hash[Symbol, Array[Prism::Node]]
    def writes(scope)
      return {} if scope.location.slice.match?(/@type\s+var\b/)

      found = Hash.new { |hash, key| hash[key] = [] } #: Hash[Symbol, Array[Prism::Node]]
      other = [] #: Array[Symbol?]
      each(scope) do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode then found[node.name] << node
        when Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::BlockLocalVariableNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode then other << node.name
        end
      end
      found.reject do |name, nodes|
        (scope.is_a?(Prism::BlockNode) && !scope.locals.include?(name)) || other.include?(name) || !LocalNotes::NAME.match?(name.to_s) || nodes.any? { @lines[_1.location.end_line - 1].to_s.match?(/#\s*(?::|@type|\$)/) }
      end
    end

    # Whether the writes give the local one filled list or hash, and at most
    # add to it after.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def literal(nodes)
      node, *more = nodes
      value = node.value if node.is_a?(Prism::LocalVariableWriteNode)
      case value
      when Prism::ArrayNode then value.elements.any? && more.all? { added?(_1) }
      when Prism::HashNode then value.elements.any? && more.empty?
      else false
      end
    end

    # The first line from which the checker's type of the local may lack a
    # value: where a block, a loop, or a rescue that writes it begins. nil
    # where the checker follows each write.
    # @rbs scope: Prism::DefNode | Prism::BlockNode
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::DefNode | Prism::BlockNode, Array[Prism::Node]) -> Integer?
    def again(scope, nodes)
      arounds(scope, nodes).map { _1.location.start_line }.min if nodes.size > 1
    end

    # The blocks, loops, and rescues in the def that hold one of the writes.
    # @rbs scope: Prism::DefNode | Prism::BlockNode
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::DefNode | Prism::BlockNode, Array[Prism::Node]) -> Array[Prism::Node]
    def arounds(scope, nodes)
      found = [] #: Array[Prism::Node]
      each(scope) do |around|
        next if !AGAIN.include?(around.class) || around.equal?(scope) || around.equal?(scope.body)

        each(around) { |node| found << around if nodes.any? { _1.equal?(node) } }
      end
      found
    end

    # @rbs write: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def value(write) = write.is_a?(Prism::LocalVariableWriteNode) ? write.value : nil

    # All that the local may hold.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> String
    def union(nodes)
      types = nodes.map { @types.fetch([_1.location.start_line, _1.location.start_character_column], ANYTHING) }.uniq
      types.include?(ANYTHING) ? ANYTHING : types.map { "(#{_1})" }.join(" | ")
    end

    # Whether the node makes a longer list of the local, as `rows += [1]`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def added?(node) = node.is_a?(Prism::LocalVariableOperatorWriteNode) && %i[+ |].include?(node.binary_operator) && node.value.is_a?(Prism::ArrayNode)

    # What the def shows of the local, or nil where the checker's own type
    # says as much.
    # @rbs scope: Prism::DefNode | Prism::BlockNode
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::DefNode | Prism::BlockNode, Array[Prism::Node]) -> String?
    def type_of(scope, nodes)
      write = nodes.first
      return unless write.is_a?(Prism::LocalVariableWriteNode)

      value = write.value
      changes = changes(scope, write.name, value.class)
      return ("::Array[untyped]" unless changes.empty?) unless value.is_a?(Prism::HashNode)

      pairs = pairs(value)
      return ("::Hash[untyped, untyped]" unless changes.empty?) if pairs.nil? || changes.any?(&:nil?)

      inside = @types[[write.location.start_line, write.location.start_character_column]]
      return if changes.empty? && pairs.values.map(&:class).uniq.one?

      record(pairs, changes.compact, touched(scope, write.name), inside)
    end

    # The type of a hash with these keys.
    # @rbs pairs: Hash[String, Prism::Node]
    # @rbs changes: Array[[String, String]]
    # @rbs touched: Array[String]
    # @rbs inside: String?
    #: (Hash[String, Prism::Node], Array[[String, String]], Array[String], String?) -> String
    def record(pairs, changes, touched, inside)
      rest = others(inside, pairs.values)
      later = changes.group_by(&:first).transform_values { |rows| rows.map(&:last).uniq }
      keys = (pairs.keys | later.keys).map do |key|
        value = pairs[key]
        first = value && shown(value, touched.include?(key), rest)
        given = [first, *later.fetch(key, [])].compact.uniq
        "#{key} => #{given.one? ? given.first : ANYTHING}"
      end
      "{ #{keys.join(", ")} }"
    end

    # The type of a value: as it is written out, or rest, what the checker
    # said of the values that are not.
    # @rbs value: Prism::Node
    # @rbs changed: bool
    # @rbs rest: String
    #: (Prism::Node, bool, String) -> String
    def shown(value, changed, rest)
      case value
      when Prism::ArrayNode then "::Array[untyped]"
      when Prism::HashNode
        inner = pairs(value)
        changed || inner.nil? || inner.empty? ? "::Hash[untyped, untyped]" : record(inner, [], [], nil)
      else PLAIN.fetch(value.class, rest)
      end
    end

    # What the checker said of the values without what the ones written out
    # are. It speaks of all of them at once.
    # @rbs type: String?
    # @rbs values: Array[Prism::Node]
    #: (String?, Array[Prism::Node]) -> String
    def others(type, values)
      held = type && type[/\A::Hash\[(?:::\w+|\([^()\[\]]*\)), (.+)\]\z/m, 1]
      return ANYTHING unless held

      members = held.start_with?("(") && held.end_with?(")") ? split(held[1...-1].to_s) : [held]
      plain = values.filter_map { PLAIN[_1.class] }
      left = members - plain
      left = members if left.empty?
      left.one? ? left.fetch(0) : "(#{left.join(" | ")})"
    end

    # The members of a union, as the checker prints it.
    # @rbs text: String
    #: (String) -> Array[String]
    def split(text)
      depth = 0
      text.split(/( \| |[\[\](){}])/).each_with_object([+""]) do |part, found|
        depth += 1 if part.match?(/\A[\[({]\z/)
        depth -= 1 if part.match?(/\A[\])}]\z/)
        part == " | " && depth.zero? ? found << +"" : found.last << part
      end
    end

    # The values by their keys, as RBS writes a key, or nil where a key is
    # not written out.
    # @rbs hash: Prism::HashNode | Prism::KeywordHashNode
    #: (Prism::HashNode | Prism::KeywordHashNode) -> Hash[String, Prism::Node]?
    def pairs(hash)
      hash.elements.to_h do |pair|
        name = pair.is_a?(Prism::AssocNode) ? key(pair.key) : nil
        return nil unless name && pair.is_a?(Prism::AssocNode)

        [name, pair.value]
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def key(node)
      case node
      when Prism::SymbolNode then node.unescaped.to_sym.inspect
      when Prism::StringNode then node.unescaped.inspect
      when Prism::IntegerNode then node.value.to_s
      end
    end

    # What the def writes into the local after its first value: the key, with
    # the class of the value where it is written out, or nil for a change
    # that the text does not show.
    # @rbs scope: Prism::DefNode | Prism::BlockNode
    # @rbs name: Symbol
    # @rbs kind: Class
    #: (Prism::DefNode | Prism::BlockNode, Symbol, Class) -> Array[[String, String]?]
    def changes(scope, name, kind)
      found = [] #: Array[[String, String]?]
      each(scope) do |node|
        case node
        when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexTargetNode, Prism::CallNode
          next unless of?(node.receiver, name)
          next if node.is_a?(Prism::CallNode) && !GROWS.fetch(kind).include?(node.name)

          found.concat(change(node))
        when Prism::LocalVariableOperatorWriteNode then found << nil if node.name == name
        end
      end
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[String, String]?]
    def change(node)
      case node
      when Prism::IndexOperatorWriteNode
        type = PLAIN.fetch(node.value.class, ANYTHING)
        [at(node.arguments, SAME.fetch(type, []).include?(node.binary_operator) ? type : ANYTHING)]
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode then [at(node.arguments, PLAIN.fetch(node.value.class, ANYTHING))]
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        only = given.first
        if %i[[]= store].include?(node.name) && given.size == 2
          name = key(only)
          [name && [name, PLAIN.fetch(given.last.class, ANYTHING)]]
        elsif %i[merge! update].include?(node.name) && node.block.nil? && given.one? && (only.is_a?(Prism::HashNode) || only.is_a?(Prism::KeywordHashNode))
          pairs(only)&.map { |name, value| [name, PLAIN.fetch(value.class, ANYTHING)] } || [nil]
        else [nil]
        end
      else [nil]
      end
    end

    # @rbs arguments: Prism::ArgumentsNode?
    # @rbs type: String
    #: (Prism::ArgumentsNode?, String) -> [String, String]?
    def at(arguments, type)
      given = arguments&.arguments || [] #: Array[Prism::Node]
      name = key(given.first) if given.one?
      name && [name, type]
    end

    # The keys whose own hash or list the def may change.
    # @rbs scope: Prism::DefNode | Prism::BlockNode
    # @rbs name: Symbol
    #: (Prism::DefNode | Prism::BlockNode, Symbol) -> Array[String]
    def touched(scope, name)
      found = [] #: Array[String]
      each(scope) do |node|
        case node
        when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexTargetNode, Prism::CallNode
          next if node.is_a?(Prism::CallNode) && GROWS.each_value.none? { |names| names.include?(node.name) }

          one = first_key(node.receiver, name)
          found << one if one
        end
      end
      found
    end

    # The key that reads from the local on the way to the value, `:a` in
    # `rows[:a][:b]`.
    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> String?
    def first_key(node, name)
      return unless node.is_a?(Prism::CallNode)

      of?(node.receiver, name) ? key(node.arguments&.arguments&.first) : first_key(node.receiver, name)
    end

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def of?(node, name) = node.is_a?(Prism::LocalVariableReadNode) && node.name == name

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
