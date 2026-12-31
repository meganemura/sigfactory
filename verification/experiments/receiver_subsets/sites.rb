# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# A mask describes allowances, not inferred receiver types.
class ReceiverSites < Prism::Visitor
  OTHER = 1
  NAMED = 2
  NUMBERED = 4
  MULTIPLE = 8

  attr_reader :groups

  def initialize
    super
    @groups = {}
    @bindings = []
  end

  def visit_lambda_node(node)
    @bindings.push({})
    super
    @bindings.pop
  end

  def visit_block_node(node)
    params = node.parameters
    names = {}
    if Prism::NumberedParametersNode === params && params.maximum == 1
      names[:_1] = NUMBERED
    elsif Prism::BlockParametersNode === params && params.parameters
      parts = params.parameters.compact_child_nodes
      parts.grep(Prism::RequiredParameterNode).each do |param|
        names[param.name] = parts.size == 1 ? NAMED : MULTIPLE
      end
    end
    @bindings.push(names)
    super
    @bindings.pop
  end

  def visit_call_node(node)
    if node.name == :method && !node.block && !node.arguments
      recv = node.receiver
      bound = @bindings[-1 - recv.depth] if Prism::LocalVariableReadNode === recv
      @groups[node.location.start_offset] = bound&.fetch(recv.name, OTHER) || OTHER
    end
    super
  end

  %i[def class module singleton_class].each do |kind|
    define_method("visit_#{kind}_node") do |node|
      previous = @bindings
      @bindings = []
      super(node)
      @bindings = previous
    end
  end
end

class SubsetTrial < Sigfactory::Semantics::Translator
  attr_accessor :sites

  def core_meta_reason(node)
    return nil if node.name == :method && sites.key?(node.location.start_offset)

    super
  end
end
