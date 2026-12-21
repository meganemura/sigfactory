# frozen_string_literal: true

require_relative "predicate_local"

module PredicateDelegates
  def self.count(sources)
    sources.flat_map do |source|
      parsed = Prism.parse(source)
      raise "invalid source" unless parsed.success?
      ConstructorParent.walk([parsed.value]).grep(Prism::DefNode).filter_map do |method|
        next if method.receiver || !method.body
        nodes = [method.body]
        nodes.each do |node|
          next if %i[def_node class_node module_node singleton_class_node].include?(node.type)
          nodes.concat(node.compact_child_nodes)
        end
        next unless nodes.any? { |node| node.is_a?(Prism::ForwardingSuperNode) }
        yield method, nodes.grep(Prism::ForwardingSuperNode) if block_given?
        kind = PredicateLocal.classify([method])
        %i[delegate fallback parameters block].include?(kind) ? kind : :other_body
      end
    end.tally
  end
end

ConstructorParent.run(ARGV) { PredicateDelegates.count(_1) } if $PROGRAM_NAME == __FILE__
