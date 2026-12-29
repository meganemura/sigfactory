# frozen_string_literal: true

require_relative "reaching_locals"

module Chain
  class LocalScopes < ReachingLocals
    def self.scope_risk?(parts,node,read)
      parts.any? do |n|
        next false if n == node
        next true if %i[def_node class_node module_node singleton_class_node].include?(n.type)
        next false unless %i[block_node lambda_node].include?(n.type)
        ResponseRoute.nodes(n).any? do |p|
          p.equal?(read) || (p.respond_to?(:name) && p.name == read.name &&
            p.type.to_s.match?(/local_variable|parameter_node/))
        end
      end
    end

    def self.measure(pairs,projects = pairs.map(&:last))
      groups = Hash.new { |h,k| h[k] = Set.new }
      report(pairs,projects) do |i,id,inputs|
        values = inputs.reduce(Set.new,:|)
        next if values.any? { |v| Symbol === v }
        types = values.map { |v| BasePremises.tags(v) }
        kind = if types.none?(&:nil?) then :literal
               elsif values.all? { |v| Prism::CallNode === v } then :calls
               else :other end
        groups[kind] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::LocalScopes.measure(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
