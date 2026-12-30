# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "results"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose whole body is a chain of calls on
  # one of their own parameters out, as `def tidy(text) = text.gsub("a", "b")`.
  # What such a method returns is what the caller's own object answers, so its
  # type takes that from the caller:
  #
  #     def tidy: [Answer] (::Sigfactory::_Answers_Desk_tidy[Answer]) -> Answer
  #
  # with an interface that holds each call of the chain (declarations). A
  # caller whose value has no type gets none back, as before.
  #
  # The interface gives each argument the type of the one literal it is: a
  # signature may have an overload for `:name` alone, and a caller must get
  # the overload that runs. A name that a signature declares with type
  # parameters of its own, or with a result that may be nil unsaid, is left
  # out by the caller (Declarations.unsaid): the checkers let such a type
  # through as it stands. So is one that the app may answer in place of a
  # library's method. `new` is left out here, since the class's own type
  # parameters come through it.
  #
  # A union or an intersection fits an interface by any one of its members,
  # and the checkers take the answer of those that say one alone: a String or
  # nil would answer `present?` with nil's false. So a def that any caller
  # hands a value of more than one class stays untyped, and a call after the
  # first is taken only on what is a String alone, since what the one before
  # it gives is the caller's to say (one?, unsaid?).
  #
  # Which callers such a type refuses though they run is the checker's
  # question (NewLines). It knows Prism and nothing of Steep or files.
  module ArgumentAnswers
    # What a decision holds for the result, the parameter's own type variable.
    TYPE = "Answer" #: String
    # The module that holds the interfaces in RBS alone, and how each starts.
    NAMESPACE = "Sigfactory" #: String
    PREFIX = "_Answers_" #: String

    # The calls whose block's value does not enter the result.
    BLOCKS = %w[select filter reject each].freeze #: Array[String]
    # A call that may run any method, or that gives a class's own parameters.
    LEFT_OUT = %w[new allocate send public_send __send__ method public_method instance_eval instance_exec class_eval class_exec then yield_self tap try try! binding extend with_options].freeze #: Array[String]
    # The calls that give a String on a String.
    TEXTS = %w[to_s strip lstrip rstrip chomp chop squeeze delete delete_prefix delete_suffix tr tr_s gsub sub upcase downcase capitalize swapcase reverse].freeze #: Array[String]
    # What a class or module itself is an object of.
    CLASSES = %w[::Module ::Class].freeze #: Array[String]
    # A class with its arguments, a class itself, and a value that has no type.
    ONE = /\A(?:untyped|nil|::[A-Z]\w*(?:::[A-Z]\w*)*(?<of>\[(?:[^\[\]]|\g<of>)*\])?|singleton\(::[\w:]+\))\z/ #: Regexp
    NAME = %r{\A(?:[a-z_]\w*[?!]?|[-+*/%])\z} #: Regexp
    # A string that RBS writes as Ruby does.
    PLAIN = /\A[ !#-\[\]-~&&[^#]]*\z/ #: Regexp

    # A def of the rule: the line it opens on, its name, the parameter, and
    # each call of the chain, the first one first: its name, the types of its
    # arguments, and "block" where it takes one.
    Found = Data.define(
      :line, #: Integer
      :name, #: String
      :parameter, #: String
      :chain #: Array[Array[String]]
    )

    # What was decided for a method: the parameter and the chain it needs.
    Row = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :parameter, #: String
      :chain #: Array[Array[String]]
    )

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      # A refinement may answer any name in the file that uses it.
      return [] if !text.include?("def ") || text.match?(/\busing\b/)

      parsed = Trees.parse(text)
      return [] unless parsed.success?

      found = [] #: Array[Found]
      queue = [parsed.value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        each = node.is_a?(Prism::DefNode) ? of(node) : nil
        found << each if each
      end
      found.sort_by(&:line)
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Found?
    def self.of(node)
      parameters = node.parameters
      body = node.body
      return nil unless parameters && body.is_a?(Prism::StatementsNode) && body.body.size == 1
      return nil if returns?(parameters)

      chain = [] #: Array[Array[String]]
      call = body.body.first #: Prism::Node?
      until (at = call.is_a?(Prism::CallNode) ? call : nil).nil?
        chain.unshift(step(at) || (return nil))
        call = at.receiver #: Prism::Node?
      end
      return nil unless call.is_a?(Prism::LocalVariableReadNode) && chain.any?

      name = call.name
      return nil unless [*parameters.requireds, *parameters.keywords].any? { |each| (each.is_a?(Prism::RequiredParameterNode) || each.is_a?(Prism::RequiredKeywordParameterNode)) && each.name == name }
      # `def tidy(_, _) = _.strip`: the name says no place.
      return nil if parameters.signature.count { |_, each| each == name } > 1
      # The chain reads it once; a block or a default of another may too.
      return nil if reads(node).count(name) != 1

      Found.new(line: node.location.start_line, name: node.name.to_s, parameter: name.to_s, chain: chain)
    end

    # Whether a default may end the def before its body.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.returns?(node) = node.is_a?(Prism::ReturnNode) || node.compact_child_nodes.any? { returns?(_1) }

    # Whether a type, as a caller hands it, is that of objects of one class,
    # or no type at all, which answers nothing.
    # @rbs type: String
    #: (String) -> bool
    def self.one?(type) = Results.arms(type).size == 1 && type.match?(ONE)

    # The names of the locals a def reads or writes, a parameter's among
    # them, but for the places where the parameters stand.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Symbol]
    def self.reads(node)
      found = [] #: Array[Symbol]
      queue = [node.parameters, node.body].compact #: Array[Prism::Node]
      while (each = queue.shift)
        queue.concat(each.compact_child_nodes)
        case each
        when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          found << each.name
        end
      end
      found
    end

    # A call as the chain holds it, nil for one that the rule leaves out.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]?
    def self.step(call)
      name = call.name.to_s
      return nil if call.safe_navigation? || !name.match?(NAME) || LEFT_OUT.include?(name)

      types = (call.arguments&.arguments || []).map { literal(_1) || (return nil) }
      block = call.block
      return [name, *types] if block.nil?
      return nil unless block.is_a?(Prism::BlockNode) && BLOCKS.include?(name) && stays?(block)

      [name, *types, "block"]
    end

    # Whether a block only ever goes back to the call that runs it: a break
    # or a return in it would give the def another value.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> bool
    def self.stays?(block)
      queue = block.compact_child_nodes #: Array[Prism::Node]
      while (node = queue.shift)
        return false if [Prism::BreakNode, Prism::ReturnNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode, Prism::DefNode, Prism::BlockArgumentNode].any? { |kind| node.is_a?(kind) }
        return false if node.is_a?(Prism::CallNode) && node.receiver.nil? && %i[binding eval].include?(node.name)

        queue.concat(node.compact_child_nodes)
      end
      true
    end

    # The type of the one literal an argument is.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.literal(node)
      case node
      when Prism::StringNode then node.unescaped.match?(PLAIN) && node.unescaped.ascii_only? ? "\"#{node.unescaped}\"" : nil
      when Prism::SymbolNode then node.unescaped.match?(/\A[a-z_]\w*[?!]?\z/) ? ":#{node.unescaped}" : nil
      when Prism::IntegerNode then node.value.to_s
      when Prism::RegularExpressionNode then "::Regexp"
      end
    end

    # Whether a call of the chain may reach a method that does not say in its
    # type what it gives, or stand on more than one class. unsaid holds the classes with such a method, by
    # name. What stands after `to_s`, where each one gives a String, is
    # asked of String's own ancestors alone, and the first call of a value
    # that is no class of no class's own methods.
    # @rbs chain: Array[Array[String]]
    # @rbs unsaid: Hash[String, Set[String]]
    # @rbs above: Array[String] -- String and its ancestors
    # @rbs text: bool -- whether each `to_s` gives a String
    # @rbs object: bool -- whether no caller hands the method a class
    # @rbs string: bool -- whether each caller hands it a String
    #: (Array[Array[String]], Hash[String, Set[String]], Array[String], text: bool, object: bool, ?string: bool) -> bool
    def self.unsaid?(chain, unsaid, above, text:, object:, string: false)
      chain.each_with_index.any? do |step, at|
        next true if at.positive? && !string

        name = step.first.to_s
        owners = unsaid.fetch(name, Set.new) #: Set[String]
        owners = owners & above if string
        owners = owners.reject { _1.start_with?("singleton(") || CLASSES.include?(_1) } if at.zero? && object
        string = TEXTS.include?(name) && (string || (name == "to_s" && text))
        owners.any?
      end
    end

    # The names of the interfaces, by the method each is for. Two methods
    # whose names RBS would spell alike are told apart by a number.
    # @rbs rows: Array[Row]
    #: (Array[Row]) -> Hash[[String, String, bool], String]
    def self.names(rows)
      taken = Hash.new(0) #: Hash[String, Integer]
      rows.sort_by { [_1.owner, _1.name, _1.singleton ? 1 : 0] }.to_h do |row|
        name = "#{PREFIX}#{"#{row.owner.delete_prefix("::")}_#{row.name}".gsub(/\W+/, "_")}"
        taken[name] += 1
        name += "__#{taken[name]}" if taken.fetch(name) > 1
        [[row.owner, row.name, row.singleton], name]
      end
    end

    # The type of the parameter of the method whose interface has the name.
    # @rbs name: String
    #: (String) -> String
    def self.type(name) = "::#{NAMESPACE}::#{name}[#{TYPE}]"

    # Whether a parameter's type is one of these.
    # @rbs type: String?
    #: (String?) -> bool
    def self.type?(type) = type.to_s.start_with?("::#{NAMESPACE}::#{PREFIX}")

    # The text of every interface, one for each call of each chain, each
    # giving the next one and the last the caller's answer.
    # @rbs rows: Array[Row]
    #: (Array[Row]) -> String?
    def self.declarations(rows)
      return nil if rows.empty?

      names = names(rows)
      body = rows.sort_by { names.fetch([_1.owner, _1.name, _1.singleton]) }.flat_map do |row|
        name = names.fetch([row.owner, row.name, row.singleton])
        row.chain.each_with_index.map do |step, at|
          called = step.first
          block = step.size > 1 && step.last == "block" ? " { (untyped) -> untyped }" : ""
          types = step[1..(block.empty? ? -1 : -2)] || []
          gives = at + 1 == row.chain.size ? TYPE : "#{name}__then#{at + 1}[#{TYPE}]"
          "  interface #{name}#{"__then#{at}" if at.positive?}[out #{TYPE}]\n    def #{called}: (#{types.join(", ")})#{block} -> #{gives}\n  end\n"
        end
      end
      "module #{NAMESPACE}\n#{body.join("\n")}end\n"
    end
  end
end
