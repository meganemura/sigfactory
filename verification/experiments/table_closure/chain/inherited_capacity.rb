# frozen_string_literal: true

require_relative "product_capacity"
require_relative "nominal_seeds"

module Chain
  class InheritedCapacity < NominalSeeds
    KINDS = %i[no_visible_call argument_shape parameter_shape].freeze

    # A module can have a different super implementation in every host.
    # Consider every suffix, even if the host could never be instantiated.
    def suffixes
      @suffixes ||= begin
        all = Hash.new { |h,k| h[k] = Set.new }
        @modules.each_value do |info|
          %w[objects itself].each do |kind|
            chain = info[kind] || []
            chain.each_with_index { |item,i| all[item] << chain.drop(i+1) }
          end
        end
        all
      end
    end

    def trial(model)
      copy = model.dup
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      outcomes = {}
      model.targets.each do |id|
        next if model.missing.include?(id)
        stops = graph.rows.fetch(id,[]).filter_map(&:stop)
        next if stops.empty? || !(stops-KINDS).empty?
        outcomes[id] = :unmapped
      end
      defs.each do |key,bodies|
        name,eigen,message = key
        owner = name.delete_prefix("::")
        paths = suffixes[eigen ? "<#{owner}>" : owner]
        bodies.each do |d|
          d.parameters&.compact_child_nodes&.each do |p|
            next unless p.respond_to?(:name) && p.name
            id = parameter_id(key,p.name)
            next unless outcomes.key?(id)
            outcomes[id] = paths.any? { |chain| lookup_chain(chain,message) } ? :parent : :absent
          end
        end
      end
      outcomes.each do |id,status|
        next if status == :absent
        graph.rows[id] = []
        graph.add(id,:capacity,literal: :optimistic)
      end
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      [copy,outcomes]
    end
  end
end
