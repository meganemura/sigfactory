# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require_relative "../diagnosis"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # A line that a person or an agent wrote, and that leaves out a nil which
  # the code gives:
  #
  #     class UsersController
  #       @user: ::User                          # @user = User.find_by(token:)
  #       def label: (?::Order order) -> String  # def label(order = nil)
  #     end
  #
  # The checker reads the variable and the parameter by the written type from
  # there on, so nothing refuses `@user.name`: a line that is wrong takes
  # findings away. Both checkers see the nil where it is written, and say so
  # only as a hint, which Project hands on for `check` alone
  # (Project#with_missed_nils).
  #
  # The finding stands on the signature, since that is the line to change, and
  # it names the places the nil comes from. What stands on a type that
  # sigfactory wrote, or that a library declares, is no finding here.
  #
  # A `belongs_to` that Rails requires gives nil only where the row it names
  # is gone, so a writer may leave that nil out.
  #
  # It is pure: the texts of the signature files, the text of a Ruby file, and
  # the rows of the checker in. It knows Prism, RBS, and nothing of Steep,
  # Rails, or files.
  class MissedNils
    ID = "Sigfactory::MissedNil" #: String
    HINT = "Ruby::IncompatibleAssignment" #: String
    ASSIGNED = /\ACannot assign a value of type `(.+)` to (?:a variable|an expression) of type `(.+)`\z/m #: Regexp
    # A type that surely has no nil: classes, their singletons, and literals.
    # An interface, an alias, and Object may have one that the text of the
    # type does not show.
    PLAIN = /\A(?:::[A-Z]\w*(?:::[A-Z]\w*)*(?:\[.*\])?|singleton\(.+\)|\[.*\]|\{.*\}|:.+|-?\d+|".*"|bool|true|false)\z/m #: Regexp
    TOPS = %w[::Object ::BasicObject ::Kernel ::NilClass].freeze #: Array[String]

    # What a signature file says of one variable or parameter. owner is the
    # class or module as the declarations nest it, method and singleton say
    # whose it is, and number is a parameter's place among the optional ones,
    # nil for a keyword.
    Written = Data.define(
      :owner, #: String
      :method, #: String?
      :name, #: String
      :singleton, #: bool
      :number, #: Integer?
      :type, #: String
      :path, #: String
      :line, #: Integer
      :column #: Integer
    )

    class Written
      # The type with each class named from the top, as the checker prints it.
      #: () -> String
      def absolute = type.gsub(/(?<![\w:"'])(?=[A-Z])/, "::")
    end

    # A place of the code that gives a variable or a parameter its value.
    Given = Data.define(
      :owner, #: String
      :method, #: String?
      :name, #: String
      :singleton, #: bool
      :number, #: Integer?
      :value #: Prism::Node?
    )

    # Whether the hint says that a value with nil goes to a place whose type
    # has none.
    # @rbs id: String
    # @rbs message: String
    #: (String, String) -> bool
    def self.hint?(id, message)
      return false unless id == HINT && (found = ASSIGNED.match(message))

      given, declared = found.captures.map(&:to_s)
      Results.arms(given.to_s).any? { _1 == "nil" || _1.end_with?("?") } && nilless?(declared.to_s)
    end

    # Whether no value of the type is nil.
    # @rbs type: String
    #: (String) -> bool
    def self.nilless?(type) = Results.arms(type).all? { |arm| PLAIN.match?(arm) && !TOPS.include?(arm) }

    # What the app's own signature files write of variables and parameters.
    # A file that does not parse stops the run before this.
    # @rbs signatures: Hash[String, String]
    #: (Hash[String, String]) -> Array[Written]
    def self.written(signatures)
      signatures.flat_map do |path, text|
        _, _, decls = RBS::Parser.parse_signature(RBS::Buffer.new(name: Pathname(path), content: text))
        decls.flat_map { declared(_1, "", path) }
      rescue RBS::ParsingError
        []
      end
    end

    # @rbs decl: untyped
    # @rbs around: String
    # @rbs path: String
    #: (untyped, String, String) -> Array[Written]
    def self.declared(decl, around, path)
      return [] unless decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module)

      owner = [around, decl.name.to_s.delete_prefix("::")].reject(&:empty?).join("::")
      decl.members.flat_map do |member|
        case member
        when RBS::AST::Members::InstanceVariable then [variable(owner, member.name.to_s, false, member.type, path)]
        when RBS::AST::Members::ClassInstanceVariable then [variable(owner, member.name.to_s, true, member.type, path)]
        when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
          member.ivar_name == false ? [] : [variable(owner, (member.ivar_name || "@#{member.name}").to_s, member.kind == :singleton, member.type, path)]
        when RBS::AST::Members::MethodDefinition then parameters(owner, member, path)
        else declared(member, owner, path)
        end
      end
    end

    # @rbs owner: String
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs type: untyped
    # @rbs path: String
    #: (String, String, bool, untyped, String) -> Written
    def self.variable(owner, name, singleton, type, path)
      at = type.location || raise(ArgumentError, "a parsed type has a place")
      Written.new(owner:, method: nil, name:, singleton:, number: nil, type: type.to_s, path:, line: at.start_line, column: at.start_column)
    end

    # The parameters that a call may leave out. Only those have a default.
    # @rbs owner: String
    # @rbs member: untyped
    # @rbs path: String
    #: (String, untyped, String) -> Array[Written]
    def self.parameters(owner, member, path)
      kinds = member.kind == :singleton_instance ? [true, false] : [member.kind == :singleton] #: Array[bool]
      member.overloads.flat_map do |overload|
        function = overload.method_type.type
        next [] unless function.is_a?(RBS::Types::Function)

        found = [] #: Array[Written]
        kinds.each do |singleton|
          function.optional_positionals.each_with_index do |param, number|
            found << variable(owner, param.name.to_s, singleton, param.type, path).with(method: member.name.to_s, number: number)
          end
          function.optional_keywords.each { |name, param| found << variable(owner, name.to_s, singleton, param.type, path).with(method: member.name.to_s) }
        end
        found
      end
    end

    # @rbs @written: Array[Written]
    # @rbs @required: ^(String, Integer, String) -> bool
    # @rbs @text: ^(String) -> String?

    # required says whether the call of a name on a line reaches nothing but
    # a `belongs_to` that Rails requires.
    # @rbs signatures: Hash[String, String]
    # @rbs required: ^(String, Integer, String) -> bool
    # @rbs &text: (String) -> String?
    #: (Hash[String, String], ^(String, Integer, String) -> bool) { (String) -> String? } -> void
    def initialize(signatures, required, &text)
      @written = MissedNils.written(signatures)
      @required = required
      @text = text
    end

    # One finding for each written type that leaves out a nil, by the hints.
    # @rbs hints: Array[Diagnostic]
    #: (Array[Diagnostic]) -> Array[Diagnostic]
    def findings(hints)
      found = {} #: Hash[Written, Array[[Diagnostic, Given]]]
      # A checker may say one place twice, once for each class of a union.
      hints.uniq { [_1.path, _1.line, _1.column] }.each do |hint|
        given = given_at(hint) or next
        next if required?(hint, given)

        line = line_of(given, hint) or next
        (found[line] ||= []) << [hint, given]
      end
      found.map { |line, places| finding(line, places) }.sort_by { [_1.path, _1.line, _1.column] }
    end

    private

    # @rbs line: Written
    # @rbs places: Array[[Diagnostic, Given]]
    #: (Written, Array[[Diagnostic, Given]]) -> Diagnostic
    def finding(line, places)
      hint, given = places.first || raise(ArgumentError, "a finding has a place")
      subject = line.method ? "#{given.name} of #{line.owner}#{line.singleton ? "." : "#"}#{line.method}" : "#{line.name} of #{line.owner}"
      type = ASSIGNED.match(hint.message)&.[](1).to_s
      source = (given.value&.slice || given.name).lines.first.to_s.strip
      gives = type == "nil" ? "is nil" : "gives `#{Diagnosis.plain(type)}`"
      more = " (and #{places.size - 1} more)" if places.size > 1
      way = "`#{source}` #{gives}"
      way = type == "nil" ? "its default is nil" : "its default #{way}" if line.method
      Diagnostic.new(path: line.path, line: line.line, column: line.column, severity: "error", id: ID,
                     message: "The signature says `#{line.type}` for #{subject}, but it can be nil: #{way} at #{hint.path}:#{hint.line}#{more}. Write `#{with_nil(line.type)}`, or keep the nil out there",
                     model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    end

    # @rbs type: String
    #: (String) -> String
    def with_nil(type) = Results.arms(type).size > 1 ? "(#{Results.arms(type).join(" | ")} | nil)" : "#{type}?"

    # The written type that the hint stands on: the one of the class around
    # the code, else the only one of the name with the type that the checker
    # named, as a superclass or a module may hold it.
    # @rbs given: Given
    # @rbs hint: Diagnostic
    #: (Given, Diagnostic) -> Written?
    def line_of(given, hint)
      named = @written.select { |line| line.method == given.method && line.singleton == given.singleton && (line.name == given.name || (given.number && line.number == given.number)) }
      own = named.select { |line| line.owner == given.owner && MissedNils.nilless?(line.absolute) }
      return own.first unless own.empty?

      type = bare(ASSIGNED.match(hint.message)&.[](2).to_s)
      same = named.select { bare(_1.type) == type }
      same.map(&:owner).uniq.size == 1 ? same.first : nil
    end

    # @rbs type: String
    #: (String) -> String
    def bare(type) = type.gsub(/(?<!\w)::/, "").delete(" ()")

    # @rbs hint: Diagnostic
    # @rbs given: Given
    #: (Diagnostic, Given) -> bool
    def required?(hint, given)
      value = given.value
      value.is_a?(Prism::CallNode) && !value.safe_navigation? && value.arguments.nil? && @required.call(hint.path, value.message_loc&.start_line || hint.line, value.name.to_s)
    end

    # @rbs hint: Diagnostic
    #: (Diagnostic) -> Given?
    def given_at(hint) = find(Trees.parse(@text.call(hint.path) || "").value, hint, [], nil, false)

    # @rbs node: Prism::Node
    # @rbs hint: Diagnostic
    # @rbs nesting: Array[String]
    # @rbs method: Prism::DefNode?
    # @rbs singleton: bool
    #: (Prism::Node, Diagnostic, Array[String], Prism::DefNode?, bool) -> Given?
    def find(node, hint, nesting, method, singleton)
      return nil if node.location.start_line > hint.line || node.location.end_line < hint.line

      case node
      when Prism::ClassNode, Prism::ModuleNode
        nesting = [*nesting, node.constant_path.slice.delete_prefix("::")]
        method = nil
        singleton = false
      when Prism::SingletonClassNode then singleton = true
      when Prism::DefNode
        method = node
        singleton ||= !node.receiver.nil?
      when Prism::CallNode
        # The methods of this block go to a module of their own.
        nesting = [*nesting, "ClassMethods"] if node.name == :class_methods && node.receiver.nil? && node.block
      end
      here = place(node, nesting, method, singleton) if node.location.start_line == hint.line && node.location.start_character_column == hint.column
      return here if here

      node.compact_child_nodes.each { |child| found = find(child, hint, nesting, method, singleton) and return found }
      nil
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs method: Prism::DefNode?
    # @rbs singleton: bool
    #: (Prism::Node, Array[String], Prism::DefNode?, bool) -> Given?
    def place(node, nesting, method, singleton)
      owner = nesting.join("::")
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
        # In the body of a class, self is the class.
        Given.new(owner:, method: nil, name: node.name.to_s, singleton: singleton || method.nil?, number: nil, value: (node.value unless node.is_a?(Prism::InstanceVariableTargetNode)))
      when Prism::OptionalParameterNode
        Given.new(owner:, method: method&.name.to_s, name: node.name.to_s, singleton:, number: method&.parameters&.optionals&.index(node), value: node.value)
      when Prism::OptionalKeywordParameterNode
        Given.new(owner:, method: method&.name.to_s, name: node.name.to_s, singleton:, number: nil, value: node.value)
      end
    end
  end
end
