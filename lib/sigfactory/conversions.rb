# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Finds where the app's code gives an object a conversion that is plainly
  # not Ruby's: a `to_i` that gives no Integer, or a `to_s` that gives no
  # String. A cast of Active Model calls the conversion of a value it does
  # not know and keeps what it gives, so a type that rests on the cast goes
  # where such an object may exist. Pure: texts in, places out. It knows
  # Prism and nothing of files, Rails, or Steep.
  #
  # Only what the text shows counts. A name that the code makes, a member
  # that data names, and a method that returns a value of an unknown class
  # stay with the premise that the type states. A delegated conversion is
  # as good as the one it reaches, which is read where it is written.
  module Conversions
    # What Ruby's own conversion gives, as the literals that give it. nil
    # is not strange: every reader that rests on a cast may be nil.
    GIVES = {
      "to_i" => [Prism::IntegerNode],
      "to_f" => [Prism::FloatNode],
      "to_d" => [], #: Array[untyped]
      "to_s" => [Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::SourceFileNode]
    }.freeze #: Hash[String, Array[untyped]]

    # The expressions whose class the text shows, but nil.
    LITERALS = [
      Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::ImaginaryNode, Prism::StringNode, Prism::InterpolatedStringNode,
      Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::SourceFileNode, Prism::SymbolNode, Prism::InterpolatedSymbolNode,
      Prism::ArrayNode, Prism::HashNode, Prism::RangeNode, Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode,
      Prism::LambdaNode, Prism::TrueNode, Prism::FalseNode, Prism::SelfNode
    ].freeze #: Array[untyped]

    # The calls that take a conversion's name and give no object one: they
    # call it, ask for it, or pass it on to another object's.
    CALLERS = %i[
      send __send__ public_send try try! respond_to? method public_method instance_method public_instance_method method_defined?
      map flat_map collect each_with_object sum inject reduce then delegate def_delegator def_delegators def_instance_delegator def_instance_delegators
      private public protected module_function undef_method remove_method
    ].freeze #: Array[Symbol]

    # Each conversion that some text makes strange, with the first place.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.strange(texts)
      found = {} #: Hash[String, String]
      texts.sort.each do |path, text|
        next unless text.match?(/to_[ifds]\b|method_missing/)

        quiet = Set.new.compare_by_identity #: Set[Prism::Node]
        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          named(node, quiet).each { |name| found[name] ||= "#{path}:#{node.location.start_line}" }
          nodes.concat(node.compact_child_nodes)
        end
      end
      found
    end

    # The conversions that a node makes strange. A parent is asked before
    # its children, and says which of them only call one.
    # @rbs node: Prism::Node
    # @rbs quiet: Set[Prism::Node]
    #: (Prism::Node, Set[Prism::Node]) -> Array[String]
    def self.named(node, quiet)
      case node
      when Prism::DefNode then written(node)
      when Prism::BlockArgumentNode
        expression = node.expression
        quiet << expression if expression
        []
      when Prism::CallNode
        (node.arguments&.arguments || []).each { quiet << _1 } if CALLERS.include?(node.name)
        []
      when Prism::AliasMethodNode
        new = node.new_name
        old = node.old_name
        quiet << new << old
        name = new.is_a?(Prism::SymbolNode) ? new.unescaped : ""
        # `alias to_s inspect` gives a String as inspect does.
        GIVES.key?(name) && !(name == "to_s" && old.slice == "inspect") ? [name] : []
      when Prism::SymbolNode, Prism::StringNode
        GIVES.key?(node.unescaped) && !quiet.include?(node) ? [node.unescaped] : []
      else []
      end
    end
    private_class_method :named

    # A def of a conversion that ends in another class, and one of
    # method_missing that answers every name with one value.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[String]
    def self.written(node)
      name = node.name.to_s
      asked = name == "method_missing" ? %w[to_i to_f to_d] : [name] & GIVES.keys
      return [] if asked.empty?

      given = ends(node.body) + returned(node.body)
      asked.select { |one| given.any? { |value| LITERALS.include?(value.class) && !GIVES.fetch(one).include?(value.class) } }
    end
    private_class_method :written

    # The expressions that a body may end with.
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
      own = (node.arguments&.arguments || []).flat_map { ends(_1) } if node.is_a?(Prism::ReturnNode)
      own + node.compact_child_nodes.flat_map { returned(_1) }
    end
    private_class_method :returned
  end
end
