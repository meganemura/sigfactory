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

    # One written type as it stands, whether the code shows anything of it or
    # not. kind is what a value does to come to it ("result", "argument",
    # "store"), "other" for a form that nothing here reads. number is the place
    # of a positional parameter.
    Claim = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :type, #: String
      :subject, #: String
      :kind, #: String
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :parameter, #: String?
      :number #: Integer?
    )

    # @rbs!
    #   type parsed = Hash[String, RBS::Source::RBS | RBS::ParsingError]
    #   type signatures = Hash[String, String] | parsed

    # Keep the original spelling for claims and observations. Only the
    # guard check resolves names, against all the files in this report.
    #: (Hash[String, String]) -> parsed
    def self.sources(signatures)
      signatures.to_h do |path, text|
        [path, source(path, text)]
      rescue RBS::ParsingError => error
        [path, error]
      end
    end

    #: (String, String | RBS::Source::RBS | RBS::ParsingError) -> RBS::Source::RBS
    def self.source(path, text)
      raise text if text.is_a?(RBS::ParsingError)
      return text if text.is_a?(RBS::Source::RBS)

      buffer, directives, declarations = RBS::Parser.parse_signature(RBS::Buffer.new(name: Pathname(path), content: text))
      RBS::Source::RBS.new(buffer, directives, declarations)
    end

    # Every written type of the files but untyped and top, which claim nothing.
    #: (signatures, ?bool) -> Array[Claim]
    def self.claims(signatures, accessors = false)
      signatures.each_key.flat_map do |path|
        decls = source(path, signatures.fetch(path)).declarations
        decls.flat_map { claimed(_1, "", path) }.compact.reject { !accessors && %w[reader writer].include?(_1.kind) }
      rescue RBS::ParsingError => e
        [Claim.new(path:, line: e.location&.start_line || 1, column: 0, type: "", subject: "a file that does not parse", kind: "other", owner: "", name: "", singleton: false, parameter: nil, number: nil)]
      end
    end

    # A leading :: starts at the root even inside another declaration.
    #: (String, String) -> String
    def self.qualified(around, target)
      target.start_with?("::") ? target.delete_prefix("::") : [around, target].reject(&:empty?).join("::")
    end

    # @rbs decl: untyped
    # @rbs around: String
    # @rbs path: String
    #: (untyped, String, String) -> Array[Claim?]
    def self.claimed(decl, around, path)
      if decl.is_a?(RBS::AST::Declarations::ClassAlias) || decl.is_a?(RBS::AST::Declarations::ModuleAlias)
        role = decl.is_a?(RBS::AST::Declarations::ClassAlias) ? "class alias" : "module alias"
        target = decl.new_name.to_s
        owner = qualified(around, target)
        at = decl.location
        return [Claim.new(path:, line: at&.start_line || 1, column: at&.start_column || 0,
                          type: decl.old_name.to_s, subject: "#{role} #{owner}", kind: "relation",
                          owner:, name: target, singleton: false, parameter: role, number: nil)]
      end

      if decl.is_a?(RBS::AST::Declarations::Interface)
        interface = qualified(around, decl.name.to_s)
        return decl.members.map { relation(_1, interface, "interface member", path) }
      end

      unless decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module)
        type = decl.respond_to?(:type) ? decl.type : nil
        return [type && claim(type, "#{decl.name}", path, "other", around, decl.name.to_s, false)]
      end

      owner = qualified(around, decl.name.to_s)
      ancestors = if decl.is_a?(RBS::AST::Declarations::Module)
                    decl.self_types.map { relation(_1, owner, "self type", path) }
                  elsif decl.super_class
                    [relation(decl.super_class, owner, "superclass", path)]
                  else
                    []
                  end #: Array[Claim?]
      decl.members.each do |member|
        part = case member
               when RBS::AST::Members::InstanceVariable, RBS::AST::Members::ClassInstanceVariable
                 own = member.is_a?(RBS::AST::Members::ClassInstanceVariable)
                 [claim(member.type, "#{member.name} of #{owner}#{" itself" if own}", path, "store", owner, member.name.to_s, own)]
               when RBS::AST::Members::ClassVariable then [claim(member.type, "#{member.name} of #{owner}", path, "other", owner, member.name.to_s, true)]
               when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
                 name = member.ivar_name == false ? nil : (member.ivar_name || "@#{member.name}").to_s
                 own = member.kind == :singleton
                 subject = "#{name || member.name} of #{owner}"
                 # An override need not return the stored value or store its input.
                 parts = [claim(member.type, subject, path, name ? "store" : "other", owner, name || member.name.to_s, own)]
                 parts << claim(member.type, subject, path, "reader", owner, member.name.to_s, own) unless member.is_a?(RBS::AST::Members::AttrWriter)
                 parts << claim(member.type, subject, path, "writer", owner, "#{member.name}=", own, nil, 0) unless member.is_a?(RBS::AST::Members::AttrReader)
                 parts
               when RBS::AST::Members::MethodDefinition
                 (member.kind == :singleton_instance ? [true, false] : [member.kind == :singleton]).flat_map { |singleton| method_claims(owner, member, singleton, path) }
               when RBS::AST::Members::Alias
                 # The new name has the type of the old one, whatever Ruby has there.
                 at = member.location
                 [Claim.new(path:, line: at&.start_line || 1, column: at&.start_column || 0, type: "alias of #{member.old_name}", subject: "#{owner}#{member.kind == :singleton ? "." : "#"}#{member.new_name}", kind: "other", owner:, name: member.new_name.to_s, singleton: member.kind == :singleton, parameter: nil, number: nil)]
               when RBS::AST::Members::Include then [relation(member, owner, "include", path)]
               when RBS::AST::Members::Extend then [relation(member, owner, "extend", path)]
               when RBS::AST::Members::Prepend then [relation(member, owner, "prepend", path)]
               when RBS::AST::Members::Base then next
               else claimed(member, owner, path)
               end
        ancestors.concat(part)
      end
      ancestors
    end

    # @rbs owner: String
    # @rbs member: untyped
    #: (untyped, String, String, String) -> Claim
    def self.relation(member, owner, role, path)
      at = member.location
      name = member.is_a?(RBS::AST::Members::Alias) ? member.new_name.to_s : member.name.to_s
      Claim.new(path:, line: at&.start_line || 1, column: at&.start_column || 0,
                type: at&.source || name, subject: "#{role} #{name} of #{owner}",
                kind: "relation", owner:, name:, singleton: role == "extend", parameter: role, number: nil)
    end

    # @rbs owner: String
    # @rbs member: untyped
    # @rbs singleton: bool
    # @rbs path: String
    #: (String, untyped, bool, String) -> Array[Claim?]
    def self.method_claims(owner, member, singleton, path)
      name = member.name.to_s
      whose = "#{owner}#{singleton ? "." : "#"}#{name}"
      several = member.overloads.size != 1
      member.overloads.flat_map do |overload|
        type = overload.method_type
        found = [] #: Array[Claim?]
        if (receiver = type.block&.self_type)
          found << claim(receiver, "self in the block of #{whose}", path, "relation", owner, name, singleton, "block self")
        end
        function = type.type
        next found + [claim(function.return_type, "the result of #{whose}", path, "other", owner, name, singleton)] unless function.is_a?(RBS::Types::Function)

        found << claim(function.return_type, "the result of #{whose}", path, several ? "other" : "result", owner, name, singleton) unless name == "initialize" || function.return_type.to_s == "void"
        (function.required_positionals + function.optional_positionals).each_with_index do |param, number|
          found << claim(param.type, "#{param.name || "parameter #{number + 1}"} of #{whose}", path, several ? "other" : "argument", owner, name, singleton, param.name&.to_s, number)
        end
        function.required_keywords.merge(function.optional_keywords).each { |keyword, param| found << claim(param.type, "#{keyword} of #{whose}", path, several ? "other" : "argument", owner, name, singleton, keyword.to_s) }
        rests = [function.rest_positionals, function.rest_keywords].compact
        rests.each do |param|
          rest = !several && param.equal?(function.rest_positionals) && function.optional_positionals.empty? && function.trailing_positionals.empty?
          prefix = param.equal?(function.rest_keywords) ? "**" : "*"
          found << claim(param.type, "#{prefix}#{param.name} of #{whose}", path, rest ? "rest" : "other", owner, name, singleton, param.name&.to_s, rest ? function.required_positionals.size : nil)
        end
        function.trailing_positionals.each_with_index do |param, index|
          label = param.name || "parameter #{function.trailing_positionals.size - index} from the end"
          found << claim(param.type, "#{label} of #{whose}", path, "other", owner, name, singleton, param.name&.to_s)
        end
        block = type.block&.type
        if block.is_a?(RBS::Types::Function)
          positions = block.required_positionals + block.optional_positionals
          positions.each_with_index do |param, index|
            label = positions.one? && !block.rest_positionals && block.trailing_positionals.empty? ? "what #{whose} hands its block" : "block parameter #{index + 1} of #{whose}"
            found << claim(param.type, label, path, "yield", owner, name, singleton)
          end
          block.required_keywords.merge(block.optional_keywords).each do |key, param|
            found << claim(param.type, "keyword #{key} that #{whose} hands its block", path, "yield", owner, name, singleton)
          end
          [block.rest_positionals, block.rest_keywords].compact.each do |param|
            found << claim(param.type, "what #{whose} hands its block through #{param.equal?(block.rest_keywords) ? "**" : "*"}#{param.name}", path, "yield", owner, name, singleton)
          end
          block.trailing_positionals.each_with_index do |param, index|
            label = "block parameter #{block.trailing_positionals.size - index} from the end for #{whose}"
            found << claim(param.type, label, path, "yield", owner, name, singleton)
          end
          found << claim(block.return_type, "what the block of #{whose} gives", path, "other", owner, name, singleton) unless block.return_type.to_s == "void"
        end
        found
      end
    end

    # @rbs type: untyped
    # @rbs subject: String
    # @rbs path: String
    # @rbs kind: String
    # @rbs owner: String
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs parameter: String?
    # @rbs number: Integer?
    #: (untyped, String, String, String, String, String, bool, ?String?, ?Integer?) -> Claim?
    def self.claim(type, subject, path, kind, owner, name, singleton, parameter = nil, number = nil)
      text = type.to_s
      return if %w[untyped top].include?(text)

      Claim.new(path:, line: type.location&.start_line || 1, column: type.location&.start_column || 0, type: text, subject:, kind:, owner:, name:, singleton:, parameter:, number:)
    end

    # @rbs signatures: signatures
    # @rbs results: Array[Results::Result]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs calls: Array[Parameters::Call]
    # @rbs &text: (String) -> String?
    #: (signatures, Array[Results::Result], Array[Results::Assignment], Array[Parameters::Call]) { (String) -> String? } -> Array[Line]
    def self.of(signatures, results, assignments, calls, &text)
      observations(signatures, Seen.new(results, assignments, calls, &text))
    end

    #: (signatures, Seen) -> Array[Line]
    def self.observations(signatures, seen)
      signatures.each_key.flat_map do |path|
        decls = source(path, signatures.fetch(path)).declarations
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

      owner = qualified(around, decl.name.to_s)
      decl.members.flat_map do |member|
        case member
        when RBS::AST::Members::InstanceVariable then [line(member.type, "#{member.name} of #{owner}", path, seen.written(owner, member.name.to_s, false))]
        when RBS::AST::Members::ClassInstanceVariable then [line(member.type, "#{member.name} of #{owner} itself", path, seen.written(owner, member.name.to_s, true))]
        when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
          name = member.ivar_name == false ? nil : (member.ivar_name || "@#{member.name}").to_s
          name ? [line(member.type, "#{name} of #{owner}", path, seen.written(owner, name, member.kind == :singleton))] : []
        when RBS::AST::Members::MethodDefinition
          (member.kind == :singleton_instance ? [true, false] : [member.kind == :singleton]).flat_map do |singleton|
            method_lines(owner, member, singleton, path, seen, in_module: decl.is_a?(RBS::AST::Declarations::Module))
          end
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
    #: (String, untyped, bool, String, Seen, in_module: bool) -> Array[Line?]
    def self.method_lines(owner, member, singleton, path, seen, in_module:)
      name = member.name.to_s
      dual = member.kind == :singleton_instance
      results = seen.results(owner, name, singleton)
      # module_function and extend self can expose one instance body on
      # both sides. Never replace an explicit singleton definition.
      results = seen.results(owner, name, false) if in_module && dual && singleton && results.empty?
      function = member.overloads.first&.method_type&.type
      return [] if (results.empty? && !dual) || member.overloads.size != 1 || !function.is_a?(RBS::Types::Function)

      whose = "#{owner}#{singleton ? "." : "#"}#{name}"
      ends = return_sites(results)
      # Nothing reads what initialize gives, and void says that nothing may.
      found = results.empty? || name == "initialize" || function.return_type.to_s == "void" ? [] : [line(function.return_type, "the result of #{whose}", path, ends)] #: Array[Line?]
      positional_hash = function.required_keywords.empty? && function.optional_keywords.empty? && !function.rest_keywords
      (function.required_positionals + function.optional_positionals).each_with_index do |param, number|
        optional = number >= function.required_positionals.size
        default = (optional ? results.filter_map { seen.default(_1, number) } : []) #: Array[[String, Integer, String]]
        passed = seen.passed(owner, name, singleton, dual) do |call|
          if optional && !function.trailing_positionals.empty?
            # A keyword hash can occupy the last required slot.
            call = Parameters.folded([], call) if positional_hash
            next if number + function.trailing_positionals.size >= call.arguments.size
          end

          call.arguments[number]&.last
        end
        found << line(param.type, "#{param.name || "parameter #{number + 1}"} of #{whose}", path, default + passed)
      end
      function.required_keywords.merge(function.optional_keywords).each do |keyword, param|
        default = (function.optional_keywords.key?(keyword) ? results.filter_map { seen.default(_1, keyword) } : []) #: Array[[String, Integer, String]]
        found << line(param.type, "#{keyword} of #{whose}", path, default + seen.passed(owner, name, singleton, dual) { _1.keywords[keyword.to_s] })
      end
      found
    end

    #: (Array[Results::Result]) -> Array[[String, Integer, String]]
    def self.return_sites(results)
      results.flat_map { |result| [[result.path, result.line, result.body], *result.returns.map { [result.path, result.line, _1] }] } #: Array[[String, Integer, String]]
    end

    # The storage line of an attribute says nothing about an overriding
    # reader or the argument of a writer. Keep missing evidence absent.
    #: (Claim, Seen) -> Line?
    def self.accessor_line(claim, seen)
      places = case claim.kind
               when "reader"
                 return if claim.type == "void" || claim.name == "initialize"

                 return_sites(seen.results(claim.owner, claim.name, claim.singleton))
               when "writer"
                 seen.passed(claim.owner, claim.name, claim.singleton) { _1.arguments.first&.last }
               else return
               end
      observed(claim.path, claim.line, claim.column, claim.type, claim.subject, places) unless places.empty?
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
      observed(path, at.start_line, at.start_column, text, subject, places)
    end

    #: (String, Integer, Integer, String, String, Array[[String, Integer, String]]) -> Line
    def self.observed(path, row, column, text, subject, places)
      # An untyped part that the line itself writes is no doubt about it.
      open, agree = places.partition { |_, _, given| Results.arms(given).include?("untyped") || (given.match?(/\buntyped\b/) && !text.match?(/\buntyped\b/)) }
      Line.new(path:, line: row, column:, type: text, subject:, agree: agree.size, open: open.map { |file, line, _| "#{file}:#{line}" }.uniq)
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
      #: (String, String, bool, ?bool) { (Parameters::Call) -> String? } -> Array[[String, Integer, String]]
      def passed(owner, name, singleton, dual = false, &given)
        key = name == "initialize" ? "::#{owner}.new" : "::#{owner}#{singleton ? "." : "#"}#{name}"
        calls = @calls.fetch(key, [])
        if dual && name != "initialize"
          # A shared declaration can give both calls the same method name.
          # Keep both possibilities for self, subclasses and union types.
          other = "::#{owner}#{singleton ? "#" : "."}#{name}"
          calls += @calls.fetch(other, []).reject { _1.reached.include?(key) }
          opposite = singleton ? "::#{owner}" : "singleton(::#{owner})"
          calls = calls.reject { _1.receiver_type == opposite }
        end
        calls.filter_map { |call| (type = given.call(call)) && [call.path, call.line, type] }
      end
    end
  end
end
