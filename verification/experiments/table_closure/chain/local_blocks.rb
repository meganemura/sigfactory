# frozen_string_literal: true

require_relative "local_scopes"

module Chain
  class LocalBlocks < LocalScopes
    def self.sources(node,read)
      prior = super
      return prior unless prior.include?(:scope)
      blocks = ResponseRoute.nodes(node).select { |n| %i[block_node lambda_node].include?(n.type) }
      flags = Set[:scope]
      blocks.each do |block|
        parts = ResponseRoute.nodes(block)
        named = block.parameters && ResponseRoute.nodes(block.parameters).any? { |n|
          n.respond_to?(:name) && n.name == read.name
        }
        if parts.include?(read)
          flags << (named ? :named : :inside)
        end
        parts.each do |n|
          next unless n.type.to_s.match?(/\Alocal_variable_.*(write|target)_node/) && n.name == read.name
          flags << (n.depth.positive? ? :captured_write : :local_write)
        end
      end
      flags
    end

    def self.measure(pairs,projects = pairs.map(&:last))
      groups = Hash.new { |h,k| h[k] = Set.new }
      report(pairs,projects) do |i,id,inputs|
        flags = inputs.reduce(Set.new,:|)
        next if flags.include?(:unknown) || !flags.include?(:scope)
        key = %i[captured_write named local_write inside].find { |k| flags.include?(k) }
        groups[key || :other] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::LocalBlocks.measure(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
