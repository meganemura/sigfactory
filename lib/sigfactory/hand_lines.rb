# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # What the code shows for each type that a person or an agent wrote under
  # sig/, place by place:
  #
  #     def title: () -> ::String    # agrees at 2 places, no type at 1
  #
  # A place agrees where the checker knows the type of the value there and
  # took it for the written one. Where the value has no type, the line stands
  # on its writer alone: the checker takes such a value for anything, a nil
  # among them. A place that does not fit is what `check` reports, so this
  # never says that a line is wrong.
  #
  # A line that the checker followed no value to is told apart: nothing
  # speaks for it. A call that the checker refuses is one it did not follow. The signature of a library's method, whose def is not in the
  # checked files, is left out, since its code is not here to ask.
  #
  # The checker has to say it with exact joins (Project#exact_joins): without
  # them `parsed || rows` has the type of parsed alone where rows has none.
  #
  # It is pure: the texts of the signature files and of the code and what the
  # checker said of the code in. It knows Prism, RBS, and nothing of Steep,
  # Rails, or files.
  module HandLines
    # One written type with what the code shows of it. number is the place of a
    # positional parameter, open holds `path:line` of each value with no type.
    Line = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :type, #: String
      :subject, #: String
      :agree, #: Integer
      :open #: Array[String]
    )

    class Line
      # Whether some value of it has no type, or no value was seen.
      #: () -> bool
      def alone? = !open.empty? || agree.zero?

      #: () -> String
      def message
        return "`#{type}` for #{subject}: the checker followed no value to it" if agree.zero? && open.empty?

        others = agree.zero? ? "and no other place speaks for the type" : "#{agree} other #{agree == 1 ? "place agrees" : "places agree"}"
        "`#{type}` for #{subject}: the value has no type at #{open.first(3).join(", ")}#{" and #{open.size - 3} more" if open.size > 3}, #{others}"
      end
    end

    # @rbs signatures: Hash[String, String]
    # @rbs results: Array[Results::Result]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs calls: Array[Parameters::Call]
    # @rbs &text: (String) -> String?
    #: (Hash[String, String], Array[Results::Result], Array[Results::Assignment], Array[Parameters::Call]) { (String) -> String? } -> Array[Line]
    def self.of(signatures, results, assignments, calls, &text)
      seen = Seen.new(results, assignments, calls, &text)
      signatures.flat_map do |path, text|
        _, _, decls = RBS::Parser.parse_signature(RBS::Buffer.new(name: Pathname(path), content: text))
        decls.flat_map { members(_1, "", path, seen) }.compact
      rescue RBS::ParsingError
        []
      end
    end

    # @rbs decl: untyped
    # @rbs around: String
    # @rbs path: String
    # @rbs seen: Seen
    #: (untyped, String, String, Seen) -> Array[Line?]
    def self.members(decl, around, path, seen)
      return [] unless decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module)

      owner = [around, decl.name.to_s.delete_prefix("::")].reject(&:empty?).join("::")
      decl.members.flat_map do |member|
        case member
        when RBS::AST::Members::InstanceVariable then [line(member.type, "#{member.name} of #{owner}", path, seen.written(owner, member.name.to_s, false))]
        when RBS::AST::Members::ClassInstanceVariable then [line(member.type, "#{member.name} of #{owner} itself", path, seen.written(owner, member.name.to_s, true))]
        when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
          name = member.ivar_name == false ? nil : (member.ivar_name || "@#{member.name}").to_s
          name ? [line(member.type, "#{name} of #{owner}", path, seen.written(owner, name, member.kind == :singleton))] : []
        when RBS::AST::Members::MethodDefinition
          (member.kind == :singleton_instance ? [true, false] : [member.kind == :singleton]).flat_map { |singleton| method_lines(owner, member, singleton, path, seen) }
        else members(member, owner, path, seen)
        end
      end
    end

    # The result and each parameter of a method that the checked code defines.
    # Which overload a value goes to is the checker's to say, so a method with
    # several is left out.
    # @rbs owner: String
    # @rbs member: untyped
    # @rbs singleton: bool
    # @rbs path: String
    # @rbs seen: Seen
    #: (String, untyped, bool, String, Seen) -> Array[Line?]
    def self.method_lines(owner, member, singleton, path, seen)
      name = member.name.to_s
      results = seen.results(owner, name, singleton)
      function = member.overloads.first&.method_type&.type
      return [] if results.empty? || member.overloads.size != 1 || !function.is_a?(RBS::Types::Function)

      whose = "#{owner}#{singleton ? "." : "#"}#{name}"
      ends = results.flat_map { |result| [[result.path, result.line, result.body], *result.returns.map { [result.path, result.line, _1] }] } #: Array[[String, Integer, String]]
      # Nothing reads what initialize gives, and void says that nothing may.
      found = name == "initialize" || function.return_type.to_s == "void" ? [] : [line(function.return_type, "the result of #{whose}", path, ends)] #: Array[Line?]
      (function.required_positionals + function.optional_positionals).each_with_index do |param, number|
        default = (number < function.required_positionals.size ? [] : results.filter_map { seen.default(_1, number) }) #: Array[[String, Integer, String]]
        found << line(param.type, "#{param.name || "parameter #{number + 1}"} of #{whose}", path, default + seen.passed(owner, name, singleton) { _1.arguments[number]&.last })
      end
      function.required_keywords.merge(function.optional_keywords).each do |keyword, param|
        default = (function.optional_keywords.key?(keyword) ? results.filter_map { seen.default(_1, keyword) } : []) #: Array[[String, Integer, String]]
        found << line(param.type, "#{keyword} of #{whose}", path, default + seen.passed(owner, name, singleton) { _1.keywords[keyword.to_s] })
      end
      found
    end

    # nil for a line that claims nothing.
    # @rbs type: untyped
    # @rbs subject: String
    # @rbs path: String
    # @rbs places: Array[[String, Integer, String]]
    #: (untyped, String, String, Array[[String, Integer, String]]) -> Line?
    def self.line(type, subject, path, places)
      text = type.to_s
      return if %w[untyped top].include?(text)

      at = type.location || raise(ArgumentError, "a parsed type has a place")
      # An untyped part that the line itself writes is no doubt about it.
      open, agree = places.partition { |_, _, given| Results.arms(given).include?("untyped") || (given.match?(/\buntyped\b/) && !text.match?(/\buntyped\b/)) }
      Line.new(path:, line: at.start_line, column: at.start_column, type: text, subject:, agree: agree.size, open: open.map { |file, line, _| "#{file}:#{line}" }.uniq)
    end

    # What the checker said, by the class and the name it is of.
    class Seen
      # Values that the text writes out, so the checker knows them.
      PLAIN = [Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode, Prism::RegularExpressionNode, Prism::InterpolatedStringNode, Prism::LambdaNode].freeze #: Array[Class]

      # @rbs @results: Hash[[String, String, bool], Array[Results::Result]]
      # @rbs @writes: Hash[[String, String, bool], Array[Results::Assignment]]
      # @rbs @calls: Hash[String, Array[Parameters::Call]]
      # @rbs @gives: Hash[[String, Integer, String], Array[Parameters::Call]]
      # @rbs @text: ^(String) -> String?

      # @rbs results: Array[Results::Result]
      # @rbs assignments: Array[Results::Assignment]
      # @rbs calls: Array[Parameters::Call]
      # @rbs &text: (String) -> String?
      #: (Array[Results::Result], Array[Results::Assignment], Array[Parameters::Call]) { (String) -> String? } -> void
      def initialize(results, assignments, calls, &text)
        @text = text
        @gives = calls.group_by { [_1.path, _1.line, _1.name] }
        @results = results.group_by { [_1.owner.to_s.delete_prefix("::"), _1.name, _1.singleton] }
        @writes = assignments.group_by { [_1.owner.to_s.delete_prefix("::"), _1.name, _1.singleton] }
        @calls = {}
        calls.each { |call| call.reached.uniq.each { (@calls[_1] ||= []) << call } }
      end

      # @rbs owner: String
      # @rbs name: String
      # @rbs singleton: bool
      #: (String, String, bool) -> Array[Results::Result]
      def results(owner, name, singleton) = @results.fetch([owner, name, singleton], [])

      # @rbs owner: String
      # @rbs name: String
      # @rbs singleton: bool
      #: (String, String, bool) -> Array[[String, Integer, String]]
      def written(owner, name, singleton) = @writes.fetch([owner, name, singleton], []).map { [_1.path, _1.line, _1.type] }

      # The value that a def gives a parameter which a call leaves out. Only
      # one that is written out or a call says anything here: a constant, which
      # the checker may or may not know, is neither for the type nor against.
      # @rbs result: Results::Result
      # @rbs key: Integer | Symbol
      #: (Results::Result, Integer | Symbol) -> [String, Integer, String]?
      def default(result, key)
        parameters = def_at(Trees.parse(@text.call(result.path) || "").value, result)&.parameters or return
        node = if key.is_a?(Integer) then parameters.optionals[key - parameters.requireds.size] if key >= parameters.requireds.size
               else parameters.keywords.find { _1.respond_to?(:name) && _1.name == key }
               end
        return unless node.is_a?(Prism::OptionalParameterNode) || node.is_a?(Prism::OptionalKeywordParameterNode)

        value = node.value
        line = value.location.start_line
        return [result.path, line, "written out"] if written_out?(value)

        return if value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode)

        # A call has no column here, so one of no type speaks for all of its
        # name on the line.
        gives = value.is_a?(Prism::CallNode) ? @gives.fetch([result.path, value.message_loc&.start_line || line, value.name.to_s], []).map { _1.gives || "untyped" } : [] #: Array[String]
        [result.path, line, gives.empty? ? "untyped" : gives.find { _1.match?(/\buntyped\b/) } || gives.fetch(0)]
      end

      # An Array or a Hash is written out only where all it holds is.
      # @rbs value: Prism::Node
      #: (Prism::Node) -> bool
      def written_out?(value)
        case value
        when Prism::ArrayNode then value.elements.all? { written_out?(_1) }
        when Prism::HashNode then value.elements.all? { _1.is_a?(Prism::AssocNode) && written_out?(_1.key) && written_out?(_1.value) }
        else PLAIN.any? { value.is_a?(_1) }
        end
      end

      # @rbs node: Prism::Node
      # @rbs result: Results::Result
      #: (Prism::Node, Results::Result) -> Prism::DefNode?
      def def_at(node, result)
        return node if node.is_a?(Prism::DefNode) && node.location.start_line == result.line && node.name.to_s == result.name

        node.compact_child_nodes.each { |child| found = def_at(child, result) and return found }
        nil
      end

      # What each call passes for one parameter. A call that leaves it out
      # says nothing of its type.
      # @rbs owner: String
      # @rbs name: String
      # @rbs singleton: bool
      # @rbs &given: (Parameters::Call) -> String?
      #: (String, String, bool) { (Parameters::Call) -> String? } -> Array[[String, Integer, String]]
      def passed(owner, name, singleton, &given)
        key = name == "initialize" ? "::#{owner}.new" : "::#{owner}#{singleton ? "." : "#"}#{name}"
        @calls.fetch(key, []).filter_map { |call| (type = given.call(call)) && [call.path, call.line, type] }
      end
    end
  end
end
