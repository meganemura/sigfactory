# frozen_string_literal: true

require_relative "guard_table"
require_relative "expression_flow"

module Chain
  class ShortGuard < GuardTable
    class Scan < ExpressionFlow
      def edge(target,kind,key,expr,requires = [])
        return super unless Prism::AndNode === expr || Prism::OrNode === expr
        tag = Prism::AndNode === expr ? :keep_falsey : :keep_truthy
        edge(target,kind,key,expr.left,requires + [tag])
        edge(target,kind,key,expr.right,requires)
      end
    end

    def self.filter(types,tags)
      return types unless tags.intersect?(%i[keep_falsey keep_truthy])
      result = types.include?("bool") ? (types - ["bool"]) | %w[true false] : types
      result = result & %w[false nil] if tags.include?(:keep_falsey)
      result = result - %w[false nil] if tags.include?(:keep_truthy)
      result
    end

    def initialize(row)
      super
      @links = []
      values.each do |id,types|
        types.clear
        row.first.rows.fetch(id,[]).each do |e|
          next if e.kind == :gate
          if e.literal && Graph.exact?(e.literal)
            types.merge(ShortGuard.filter(Set[e.literal],e.requires))
          elsif sources[id].include?(e.source) && !e.message && !e.requires.include?(:free_result)
            @links << [id,e.source,e.requires]
          end
        end
      end
    end

    def propagate
      loop do
        before = values.values.sum(&:size)
        @links.each { |id,source,tags| values[id].merge(ShortGuard.filter(values[source],tags)) }
        break if values.values.sum(&:size) == before
      end
      self
    end

    def self.report(pairs,projects)
      runs = pairs.map { Scan.gather(*_1,extend_contracts: true) }
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        old = GuardTable.new(row).solve.values
        current = new(row).solve.values
        row.first.rows.each do |id,edges|
          %i[keep_falsey keep_truthy].each { |tag| groups[tag] << [i,id] if edges.any? { _1.requires.include?(tag) } }
        end
        (old.keys | current.keys).each do |id|
          next if old[id] == current[id]
          kind = !old[id] ? :added : !current[id] ? :removed : :changed
          groups[kind] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      GuardTable.report(data)
      super(data)
    end
  end
end
