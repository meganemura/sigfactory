# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "outline"

module Sigfactory
  # Finds where the app's code gives an object a conversion that the text
  # does not show to be Ruby's: a `to_i` that may give no Integer, or a
  # `to_s` that may give no String. A cast of Active Model calls the
  # conversion of a value it does not know and keeps what it gives, so a
  # type that rests on the cast goes where such an object may exist. Pure:
  # texts in, places out. It knows Prism and nothing of files, Rails, or
  # Steep.
  #
  # It lists what shows the class and never what is strange, since a list of
  # strange bodies is never whole. Only a conversion that the text names
  # counts: one whose name the code computes stays with the premise that
  # the type states. A conversion that calls the same one on another object
  # is as good as that one, which is read where it is written.
  module Conversions
    # What Ruby's own conversion gives, as the literals that give it.
    GIVES = {
      "to_i" => [Prism::IntegerNode],
      "to_f" => [Prism::FloatNode],
      "to_d" => [], #: Array[untyped]
      "to_s" => [Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::SourceFileNode]
    }.freeze #: Hash[String, Array[untyped]]

    # The method of Kernel that gives the class, or raises.
    KERNEL = { "to_i" => :Integer, "to_f" => :Float, "to_d" => :BigDecimal, "to_s" => :String }.freeze #: Hash[String, Symbol]

    # What answers a conversion that its object has no method for. Every
    # object has a to_s, but one that starts from nothing.
    MISSING = "method_missing" #: String
    CODE = /\b(?:#{ClosedWorld::STRING_EVALS.join("|")})\b/ #: Regexp
    BARE = /\b(?:BasicObject|ProxyObject|undef|undef_method)\b/ #: Regexp

    # The calls whose first argument is a name they call or ask for.
    CALLERS = %i[
      send __send__ public_send try try! respond_to? method public_method instance_method public_instance_method method_defined?
      map flat_map collect sum inject reduce then
    ].freeze #: Array[Symbol]

    # The calls that give an object a conversion under its own name, by
    # another object's of that name, or give none.
    PASSES = %i[delegate def_delegators def_instance_delegators private public protected undef_method remove_method].freeze #: Array[Symbol]
    # The ones that give it under a last argument of its own.
    RENAMES = %i[def_delegator def_instance_delegator].freeze #: Array[Symbol]

    # Each conversion that some text may make strange, with the first place.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.strange(texts)
      # The searches read each text with its hidden names beside it.
      shown = texts.transform_values { shown(_1) }
      asked = texts.select { |path, _| shown.fetch(path).match?(/to_[ifds]\b|method_missing/) }.sort.to_h
      return {} if asked.empty?

      # Few conversions end with a call of Kernel, so a text is read for
      # one of its names only when one does.
      answered = {} #: Hash[Symbol, bool]
      replaced = ->(name) { answered.fetch(name) { answered[name] = texts.any? { |path, text| shown.fetch(path).match?(/\b#{name}\b/) && replaced?(text, name) } } } #: ^(Symbol) -> bool
      bare = shown.each_value.any? { _1.match?(BARE) }
      # A string is code only where some text runs one.
      runs = shown.each_value.any? { _1.match?(CODE) }
      missing = bare ? GIVES.keys : GIVES.keys - ["to_s"]
      found = {} #: Hash[String, String]
      asked.each do |path, text|
        quiet = Set.new.compare_by_identity #: Set[Prism::Node]
        nodes = [[Prism.parse(text).value, nil]] #: Array[[Prism::Node, Integer?]]
        nodes.each do |node, within|
          line = within || node.location.start_line
          named(node, quiet, replaced).flat_map { _1 == MISSING ? missing : [_1] }.each { |name| found[name] ||= "#{path}:#{line}" }
          nodes.concat(node.compact_child_nodes.map { [_1, within] })
          code = Outline.code(node) if runs
          nodes << [Prism.parse(code).value, line] if code&.match?(/to_[ifds]\b|method_missing/)
        end
      end
      found
    end

    # A text, with each name that it hides after it, for a search.
    # @rbs text: String
    #: (String) -> String
    def self.shown(text)
      return text unless Outline.hides_name?(text)

      names = [] #: Array[String]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        name = Outline.spelled(node) || Outline.code(node)
        names << name.scrub if name
        nodes.concat(node.compact_child_nodes)
      end
      [text.scrub, *names].join("\n")
    end
    private_class_method :shown

    # Whether a text mentions a method of Kernel as anything but a call of
    # it, a constant, or the old name of an `alias`. Those leave the method
    # alone, and a list of what may replace it is never whole: a def, an
    # `alias`, an `undef`, a `define_method`, a delegator, or a hash of
    # names that a loop defines. A string counts where it is the name, or code that names
    # it so.
    # @rbs text: String
    # @rbs name: Symbol
    #: (String, Symbol) -> bool
    def self.replaced?(text, name)
      quiet = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::DefNode then node.name == name
        when Prism::AliasMethodNode
          quiet << node.old_name
          false
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then Outline.spelled(node) == name.to_s && !quiet.include?(node)
        else
          code = Outline.code(node)
          !code.nil? && (code == name.to_s || code.match?(/(?:\b(?:def|alias|undef)\b.*\b|(?<!:):|["'])#{name}\b/))
        end
      end
    end
    private_class_method :replaced?

    # The conversions, and method_missing, that a node may make strange. A
    # parent is asked before its children, and says which of them only call
    # one.
    # @rbs node: Prism::Node
    # @rbs quiet: Set[Prism::Node]
    # @rbs replaced: ^(Symbol) -> bool
    #: (Prism::Node, Set[Prism::Node], ^(Symbol) -> bool) -> Array[String]
    def self.named(node, quiet, replaced)
      case node
      when Prism::DefNode then written(node, replaced)
      when Prism::BlockArgumentNode
        expression = node.expression
        quiet << expression if expression
        []
      when Prism::CallNode
        called(node).each { quiet << _1 }
        []
      when Prism::UndefNode
        node.names.each { quiet << _1 }
        []
      when Prism::AliasMethodNode
        quiet << node.old_name
        []
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        name = Outline.spelled(node)
        name && (GIVES.key?(name) || name == MISSING) && !quiet.include?(node) ? [name] : []
      else []
      end
    end
    private_class_method :named

    # The arguments of a call that name a conversion and make none.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.called(node)
      given = node.arguments&.arguments || []
      return given if PASSES.include?(node.name)
      return given.first(1) if CALLERS.include?(node.name)
      return given.drop(1) if node.name == :alias_method
      return [] unless RENAMES.include?(node.name)

      last = given.last
      reached = given[1]
      given.size < 3 || (last.is_a?(Prism::SymbolNode) && reached.is_a?(Prism::SymbolNode) && last.unescaped == reached.unescaped) ? given : given.first(2)
    end
    private_class_method :called

    # A def of a conversion with an end that does not show its class, and
    # one of method_missing with an end that is not super.
    # @rbs node: Prism::DefNode
    # @rbs replaced: ^(Symbol) -> bool
    #: (Prism::DefNode, ^(Symbol) -> bool) -> Array[String]
    def self.written(node, replaced)
      name = node.name.to_s
      return [] unless GIVES.key?(name) || name == MISSING

      given = ends(node.body) + returned(node.body)
      return given.any? && given.all? { above?(_1) && !left?(_1) } ? [] : [name] if name == MISSING

      given.all? { shown?(_1, name, replaced) } ? [] : [name]
    end
    private_class_method :written

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.above?(node) = node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
    private_class_method :above?

    # Whether an expression at the end of a conversion shows that it gives
    # the class of Ruby's own, or nil, which every reader that rests on a
    # cast may be, or nothing at all.
    # @rbs node: Prism::Node
    # @rbs name: String
    # @rbs replaced: ^(Symbol) -> bool
    #: (Prism::Node, String, ^(Symbol) -> bool) -> bool
    def self.shown?(node, name, replaced)
      return false if left?(node)
      return true if node.is_a?(Prism::NilNode) || above?(node) || GIVES.fetch(name).include?(node.class)
      return false unless node.is_a?(Prism::CallNode)

      node.receiver ? node.name.to_s == name : (node.name == KERNEL.fetch(name) || node.name == :raise) && !replaced.call(node.name)
    end
    private_class_method :shown?

    # Whether the block written on a call may end the call with a value of
    # its own, as in `super { break "none" }`. A call that hands a value to
    # its block may give back what `next` gives there. What a `return` in
    # the block gives is an end of the def (returned).
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.left?(node)
      return false unless node.is_a?(Prism::CallNode) || above?(node)

      block = node.compact_child_nodes.find { _1.is_a?(Prism::BlockNode) }
      nodes = [block].compact #: Array[Prism::Node]
      nodes.each { |inside| nodes.concat(inside.compact_child_nodes) }
      nodes.any? { |inside| inside.is_a?(Prism::BreakNode) || inside.is_a?(Prism::NextNode) || (inside.is_a?(Prism::CallNode) && inside.name == :throw) }
    end
    private_class_method :left?

    # The expressions that a body may end with. One that is not taken apart
    # here is an end itself.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.ends(node)
      case node
      when nil then []
      when Prism::StatementsNode then ends(node.body.last)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::ElseNode, Prism::WhenNode, Prism::InNode then ends(node.statements)
      when Prism::IfNode then ends(node.statements) + ends(node.subsequent)
      when Prism::UnlessNode then ends(node.statements) + ends(node.else_clause)
      when Prism::CaseNode, Prism::CaseMatchNode then node.conditions.flat_map { ends(_1) } + ends(node.else_clause)
      when Prism::BeginNode then ends(node.statements) + ends(node.rescue_clause) + ends(node.else_clause)
      when Prism::RescueNode then ends(node.statements) + ends(node.subsequent)
      when Prism::RescueModifierNode then ends(node.expression) + ends(node.rescue_expression)
      when Prism::OrNode, Prism::AndNode then ends(node.left) + ends(node.right)
      else [node]
      end
    end
    private_class_method :ends

    # What each `return` of the def itself gives.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.returned(node)
      return [] if node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode)

      own = [] #: Array[Prism::Node]
      if node.is_a?(Prism::ReturnNode) && (given = node.arguments)
        # `return 1, 2` gives an Array, so its arguments are one end.
        own = given.arguments.one? ? given.arguments.flat_map { ends(_1) } : [given]
      end
      own + node.compact_child_nodes.flat_map { returned(_1) }
    end
    private_class_method :returned
  end
end
