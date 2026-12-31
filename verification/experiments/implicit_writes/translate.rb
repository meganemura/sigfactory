# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# Collect possible writes in the fixed fixtures. This is not a model of
# which rescue test is selected or which arguments a particular call supplies.
class WithEntryWrites < Sigfactory::Semantics::Translator
  def translate(text)
    @initializers = {}
    nodes = [Prism.parse(text).value]
    nodes.each do |node|
      nodes.concat(node.compact_child_nodes)
      next unless [Prism::DefNode, Prism::BlockNode, Prism::LambdaNode].include?(node.class)
      next unless node.body

      params = node.parameters
      params = params.parameters if Prism::BlockParametersNode === params
      next unless Prism::ParametersNode === params

      defaults = params.optionals + params.keywords.grep(Prism::OptionalKeywordParameterNode)
      @initializers[key(node.body)] = defaults.map(&:value) unless defaults.empty?
    end
    super
  end

  private

  def key(node) = [node.type, node.location.start_offset]

  def translate_node(node, nesting)
    return super unless node

    effects = @initializers.fetch(key(node), []).map do |value|
      Sigfactory::Semantics::Branch.new(
        cond: Sigfactory::Semantics::Lit.new(ty: :bool),
        then_branch: translate_node(value, nesting),
        else_branch: Sigfactory::Semantics::Lit.new(ty: :nil)
      )
    end
    if Prism::RescueNode === node
      node.exceptions.each { |expr| effects << translate_node(expr, nesting) }
      effects << translate_node(node.reference, nesting) if node.reference
    end
    effects.empty? ? super : Sigfactory::Semantics::Seq.new(exprs: effects + [super])
  end
end
