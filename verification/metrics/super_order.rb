# frozen_string_literal: true

require_relative "super_fallback"

module SuperOrder
  def self.reason(method)
    return unless SuperFallback.reason(method) == :sequence_or_wrapped
    return :wrapped unless method.body.is_a?(Prism::StatementsNode)
    pending = method.compact_child_nodes
    sites = []
    until pending.empty?
      node = pending.pop
      next if %i[def_node class_node module_node singleton_class_node].include?(node.type)
      sites << node if %i[super_node forwarding_super_node].include?(node.type)
      pending.concat(node.compact_child_nodes)
    end
    return :multiple unless sites.one?
    body = method.body.body
    index = body.index(sites.first)
    return :nested unless index
    return :both if index.positive? && index < body.size - 1
    rest = body.reject { _1.equal?(sites.first) }
    kind = if rest.all? { _1.type == :instance_variable_write_node }
      rhs = rest.map { _1.value.type }.uniq
      source = if rhs == [:string_node]
        :string
      elsif rhs == [:local_variable_read_node]
        :local
      elsif rhs.include?(:call_node)
        :with_call
      else
        :other
      end
      :"#{method.name == :initialize ? :init : :method}_ivar_#{source}"
    elsif rest.all? { _1.type == :call_node }
      :calls
    else
      :other
    end
    :"#{index.zero? ? :after : :before}_#{kind}"
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { puts JSON.generate(YieldScope.measure(_1, classifier: SuperOrder, unit: :sequence_or_wrapped)) }
end
