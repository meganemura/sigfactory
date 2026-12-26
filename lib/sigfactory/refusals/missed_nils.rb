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
  # is gone, so a writer may leave that nil out. So may one whose code keeps
  # the nil out of the variable right behind the write, by a raise or by
  # another value.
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
    # The calls that give their receiver back, or nil for it.
    SAME = %i[tap itself presence freeze].freeze #: Array[Symbol]
    TOPS = %w[::Object ::BasicObject ::Kernel ::NilClass].freeze #: Array[String]

    # What a signature file says of one variable or parameter. owner is the
    # class or module as the declarations nest it, method and singleton say
    # whose it is, and number is a parameter's place among the positional ones,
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
      :value, #: Prism::Node?
      :parents #: Array[Prism::Node]
    )

    # Whether the row is such a hint. One that the Steepfile gave another level
    # is the checker's own word.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> bool
    def self.asked?(row) = row.severity == "hint" && hint?(row.id.to_s, row.message)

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
          function.optional_positionals.each_with_index do |param, index|
            found << variable(owner, param.name.to_s, singleton, param.type, path).with(method: member.name.to_s, number: function.required_positionals.size + index)
          end
          function.optional_keywords.each { |name, param| found << variable(owner, name.to_s, singleton, param.type, path).with(method: member.name.to_s) }
        end
        found
      end
    end

    # The expressions a value may come from: through parentheses, both ways
    # of a condition, the locals of the def, and calls that give their
    # receiver back.
    # @rbs node: Prism::Node?
    # @rbs method: Prism::DefNode?
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Prism::DefNode?, ?Array[Symbol]) -> Array[Prism::Node]
    def self.ends(node, method, seen = [])
      parts = case node
              when Prism::ParenthesesNode then [node.body]
              when Prism::StatementsNode then [node.body.last]
              when Prism::BeginNode then [node.statements]
              when Prism::IfNode then [node.statements, node.subsequent]
              when Prism::UnlessNode then [node.statements, node.else_clause]
              when Prism::ElseNode then [node.statements]
              when Prism::OrNode then [node.left, node.right]
              when Prism::AndNode then [node.right]
              when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then [node.value]
              when Prism::CallNode then SAME.include?(node.name) && node.receiver ? [node.receiver] : (return [node])
              when Prism::LocalVariableReadNode
                writes = method && !seen.include?(node.name) ? MissedNils.writes(method, node.name) : [] #: Array[Prism::Node]
                return [node] if writes.empty?

                seen = [*seen, node.name]
                writes
              when nil then return []
              else return [node]
              end #: Array[Prism::Node?]
      parts.flat_map { ends(_1, method, seen) }
    end

    # What the def writes to a local.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Node]
    def self.writes(node, name)
      own = case node
            when Prism::LocalVariableWriteNode then node.name == name ? [node.value] : []
            when Prism::MultiWriteNode then node.lefts.each_with_index.filter_map { |left, index| part(node, index) if left.is_a?(Prism::LocalVariableTargetNode) && left.name == name }
            else []
            end #: Array[Prism::Node]
      own + node.compact_child_nodes.flat_map { writes(_1, name) }
    end

    # What a multiple assignment gives its target at a place, where it writes
    # that out.
    # @rbs node: Prism::MultiWriteNode
    # @rbs index: Integer
    #: (Prism::MultiWriteNode, Integer) -> Prism::Node?
    def self.part(node, index)
      value = node.value
      value.elements[index] if value.is_a?(Prism::ArrayNode) && value.elements.first(index + 1).none?(Prism::SplatNode)
    end

    # Whether the code keeps the nil out of the variable once it is written:
    #
    #     @user = find(id) or raise "no user"
    #     raise "no user" unless @user       # behind the write
    #     @user ||= User.new                 # behind the write
    #
    # A `return` there leaves the nil in the variable.
    # @rbs given: Given
    #: (Given) -> bool
    def self.kept_out?(given)
      return false if given.method

      path = given.parents
      path = path.drop((path.rindex { _1.is_a?(Prism::DefNode) } || -1) + 1)
      path.each_cons(2).any? do |around, node|
        case around
        when Prism::OrNode then around.left.equal?(node) && node.equal?(path.last) && raises?(around.right)
        when Prism::StatementsNode then around.body.drop_while { !_1.equal?(node) }.drop(1).any? { ruled_out?(_1, given.name.to_sym) }
        else false
        end
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.ruled_out?(node, name)
      case node
      when Prism::InstanceVariableOrWriteNode then node.name == name && !node.value.is_a?(Prism::NilNode)
      when Prism::UnlessNode then variable?(node.predicate, name) && raises?(node.statements)
      when Prism::IfNode
        asked = node.predicate
        asked.is_a?(Prism::CallNode) && %i[nil? ! blank?].include?(asked.name) && variable?(asked.receiver, name) && raises?(node.statements)
      when Prism::OrNode then variable?(node.left, name) && raises?(node.right)
      else false
      end
    end

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.variable?(node, name)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :present?
      node.is_a?(Prism::InstanceVariableReadNode) && node.name == name
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.raises?(node)
      node = node.body.last if node.is_a?(Prism::StatementsNode)
      node.is_a?(Prism::CallNode) && node.receiver.nil? && %i[raise fail].include?(node.name)
    end

    # @rbs @written: Array[Written]
    # @rbs @required: ^(String, Integer, String) -> bool
    # @rbs @above: ^(String) -> Array[String]
    # @rbs @text: ^(String) -> String?

    # required says whether the call of a name on a line reaches nothing but
    # a `belongs_to` that Rails requires. above gives the classes and modules
    # that an object of a class has its variables and methods from, nearest
    # first.
    # @rbs signatures: Hash[String, String]
    # @rbs required: ^(String, Integer, String) -> bool
    # @rbs above: ^(String) -> Array[String]
    # @rbs &text: (String) -> String?
    #: (Hash[String, String], ^(String, Integer, String) -> bool, ^(String) -> Array[String]) { (String) -> String? } -> void
    def initialize(signatures, required, above, &text)
      @written = MissedNils.written(signatures)
      @required = required
      @above = above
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
        next if required?(hint, given) || MissedNils.kept_out?(given)

        line = line_of(given) or next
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
    # the code, else of the nearest class or module above it.
    # @rbs given: Given
    #: (Given) -> Written?
    def line_of(given)
      named = @written.select { |line| line.method == given.method && line.singleton == given.singleton && line.number == given.number && (given.number || line.name == given.name) }
      return if named.empty?

      owner = [given.owner, *@above.call(given.owner)].find { |name| named.any? { _1.owner == name } }
      named.find { |line| line.owner == owner && MissedNils.nilless?(line.absolute) }
    end

    # Whether the nil may be the one of a required `belongs_to`, and nothing
    # in the value is a nil written out.
    # @rbs hint: Diagnostic
    # @rbs given: Given
    #: (Diagnostic, Given) -> bool
    def required?(hint, given)
      method = given.parents.reverse_each.find { _1.is_a?(Prism::DefNode) }
      ends = MissedNils.ends(given.value, (method if method.is_a?(Prism::DefNode)))
      ends.none?(Prism::NilNode) && ends.any? do |value|
        value.is_a?(Prism::CallNode) && !value.safe_navigation? && value.arguments.nil? &&
          @required.call(hint.path, value.message_loc&.start_line || hint.line, value.name.to_s)
      end
    end

    # @rbs hint: Diagnostic
    #: (Diagnostic) -> Given?
    def given_at(hint) = find(Trees.parse(@text.call(hint.path) || "").value, hint, [], nil, false, [])

    # @rbs node: Prism::Node
    # @rbs hint: Diagnostic
    # @rbs nesting: Array[String]
    # @rbs method: Prism::DefNode?
    # @rbs singleton: bool
    # @rbs parents: Array[Prism::Node]
    #: (Prism::Node, Diagnostic, Array[String], Prism::DefNode?, bool, Array[Prism::Node]) -> Given?
    def find(node, hint, nesting, method, singleton, parents)
      return nil if node.location.start_line > hint.line || node.location.end_line < hint.line

      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : [*nesting, name]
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
      here = place(node, nesting, method, singleton, parents) if node.location.start_line == hint.line && node.location.start_character_column == hint.column
      return here if here

      parents = [*parents, node]
      node.compact_child_nodes.each { |child| found = find(child, hint, nesting, method, singleton, parents) and return found }
      nil
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs method: Prism::DefNode?
    # @rbs singleton: bool
    # @rbs parents: Array[Prism::Node]
    #: (Prism::Node, Array[String], Prism::DefNode?, bool, Array[Prism::Node]) -> Given?
    def place(node, nesting, method, singleton, parents)
      owner = nesting.join("::")
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
        value = if !node.is_a?(Prism::InstanceVariableTargetNode) then node.value
                elsif (several = parents.last).is_a?(Prism::MultiWriteNode) && (index = several.lefts.index { _1.equal?(node) }) then MissedNils.part(several, index)
                end
        # In the body of a class, self is the class.
        Given.new(owner:, method: nil, name: node.name.to_s, singleton: singleton || method.nil?, number: nil, value: value, parents: [*parents, node])
      when Prism::OptionalParameterNode
        Given.new(owner:, method: method&.name.to_s, name: node.name.to_s, singleton:, number: (method&.parameters&.requireds&.size || 0) + (method&.parameters&.optionals&.index(node) || 0), value: node.value, parents: [*parents, node])
      when Prism::OptionalKeywordParameterNode
        Given.new(owner:, method: method&.name.to_s, name: node.name.to_s, singleton:, number: nil, value: node.value, parents: [*parents, node])
      end
    end
  end
end
