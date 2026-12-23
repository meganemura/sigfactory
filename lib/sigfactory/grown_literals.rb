# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "implements"
require_relative "local_notes"

module Sigfactory
  # Finds the refusals that hold a local hash or list to the values it was
  # first written with:
  #
  #     options = { limit: nil, title: "Orders" }
  #     options[:limit] = 3
  #     options[:limit] + 1
  #     options[:title].upcase
  #
  # The checker gives the hash one type for all its values, `String?`, so it
  # refuses the 3, the `+`, and the `upcase` for the nil of another key. No
  # one said that the hash holds nothing else, and Ruby takes each line.
  #
  # `written` gives the text with a note that says what the def shows of
  # each key: the class of a value that is written out where nothing gives
  # the key another, what the checker said of the hash for a value that is a
  # call, and untyped for a key that a later line writes. A list that a later
  # line changes holds untyped elements. The checker then says what is left
  # of its refusals, so `options[:title].upcsae` and `options.lenght` stay.
  #
  # Only a local that no other value is given to, in a def of its own lines,
  # whose type no person wrote there, is read so. It is pure: a text, the
  # diagnostics, and what the checker said of each write of a local in. It
  # knows Prism and nothing of Steep or files.
  class GrownLiterals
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

    # A local's def, its name, the line of the note, and the type it gives.
    Note = Data.define(
      :scope, #: Prism::DefNode
      :name, #: Symbol
      :line, #: Integer
      :type #: String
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
        next false if left.include?([row.line, row.column, row.id]) || !GrownLiterals.may?(row)

        @notes.any? { |note| within?(note.scope, row.line) && names?(row.line, note.name) && came.none? { within?(note.scope, _1) } }
      end
    end

    private

    # @rbs lines: Array[Integer]
    #: (Array[Integer]) -> Array[Note]
    def notes(lines)
      result = Prism.parse(@text)
      return [] unless result.success?

      found = [] #: Array[Note]
      each(result.value) do |scope|
        next unless scope.is_a?(Prism::DefNode) && scope.end_keyword_loc

        asked = lines.select { within?(scope, _1) }
        next if asked.empty?

        given = literals(scope).filter_map do |write|
          type = type_of(scope, write) if asked.any? { names?(_1, write.name) }
          [write.name, type] if type
        end #: Array[[Symbol, String]]
        next if given.empty?

        LocalNotes.open_lines(scope, @lines).zip(given) { |line, one| found << Note.new(scope:, name: one[0], line:, type: one[1]) if one }
      end
      found
    end

    # @rbs scope: Prism::DefNode
    # @rbs line: Integer
    #: (Prism::DefNode, Integer) -> bool
    def within?(scope, line) = line.between?(scope.location.start_line, scope.location.end_line)

    # @rbs line: Integer
    # @rbs name: Symbol
    #: (Integer, Symbol) -> bool
    def names?(line, name) = @lines[line - 1].to_s.match?(/(?<![\w@$:.])#{Regexp.escape(name.to_s)}(?![\w?!])/)

    # The writes of a filled list or hash, each the one place that gives its
    # local a value, with no type of a person's beside it.
    # @rbs scope: Prism::DefNode
    #: (Prism::DefNode) -> Array[Prism::LocalVariableWriteNode]
    def literals(scope)
      writes = Hash.new { |hash, key| hash[key] = [] } #: Hash[Symbol, Array[Prism::Node]]
      each(scope) do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
          writes[node.name] << node
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
          name = node.name
          writes[name] << node if name
        end
      end
      return [] if scope.location.slice.match?(/@type\s+var\b/)

      writes.filter_map do |name, nodes|
        node, *more = nodes
        next unless node.is_a?(Prism::LocalVariableWriteNode) && LocalNotes::NAME.match?(name.to_s)

        value = node.value
        next unless (value.is_a?(Prism::ArrayNode) || value.is_a?(Prism::HashNode)) && value.elements.any?
        next unless more.all? { value.is_a?(Prism::ArrayNode) && added?(_1) }

        node unless @lines[node.location.end_line - 1].to_s.match?(/#\s*(?::|@type|\$)/)
      end
    end

    # Whether the node makes a longer list of the local, as `rows += [1]`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def added?(node) = node.is_a?(Prism::LocalVariableOperatorWriteNode) && %i[+ |].include?(node.binary_operator) && node.value.is_a?(Prism::ArrayNode)

    # What the def shows of the local, or nil where the checker's own type
    # says as much.
    # @rbs scope: Prism::DefNode
    # @rbs write: Prism::LocalVariableWriteNode
    #: (Prism::DefNode, Prism::LocalVariableWriteNode) -> String?
    def type_of(scope, write)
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
    # @rbs scope: Prism::DefNode
    # @rbs name: Symbol
    # @rbs kind: Class
    #: (Prism::DefNode, Symbol, Class) -> Array[[String, String]?]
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
    # @rbs scope: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> Array[String]
    def touched(scope, name)
      found = [] #: Array[String]
      each(scope) do |node|
        case node
        when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexTargetNode, Prism::CallNode
          next if node.is_a?(Prism::CallNode) && GROWS.each_value.none? { |names| names.include?(node.name) }

          inner = node.receiver
          inner = inner.receiver while inner.is_a?(Prism::CallNode) && inner.name == :[] && !of?(inner.receiver, name)
          one = key(inner.arguments&.arguments&.first) if inner.is_a?(Prism::CallNode) && of?(inner.receiver, name)
          found << one if one
        end
      end
      found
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
