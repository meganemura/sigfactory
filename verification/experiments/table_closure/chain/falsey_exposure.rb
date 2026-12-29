# frozen_string_literal: true

require_relative "short_guard"

module Chain
  class FalseyExposure
    class Scan < ShortGuard::Scan
      def edge(target,kind,key,expr,requires = [])
        return super unless Prism::AndNode === expr
        @sequence = (@sequence || 0) + 1
        token = @sequence
        edge(target,kind,key,expr.left,requires + [:keep_falsey,[:lhs,token]])
        edge(target,kind,key,expr.right,requires + [[:rhs,token]])
      end
    end

    def self.risk(edges,table,id)
      types = table.values.fetch(id)
      missing = Set["nil","false"] - types
      missing.delete("false") if types.include?("bool")
      return if missing.empty?
      anchors,leaks = edges.reject { _1.kind == :gate }.partition do |e|
        (e.literal && Graph.exact?(e.literal)) ||
          (table.sources[id].include?(e.source) && !e.message && !e.requires.include?(:free_result))
      end
      return if anchors.empty?
      tokens = leaks.flat_map do |e|
        next [] if e.requires.include?(:keep_truthy)
        e.requires.grep(Array).filter_map { |side,n| n if side == :lhs }
      end
      return unless tokens.any? { |n| anchors.all? { |e| e.requires.include?([:rhs,n]) } }
      missing.to_a.sort
    end

    def self.report(pairs,projects)
      runs = pairs.map { Scan.gather(*_1,extend_contracts: true) }
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        table = ShortGuard.new(row).solve
        table.support.each do |id,users|
          gap = risk(row.first.rows.fetch(id),table,id)
          next unless gap
          groups[gap] << [i,id]
          users.each { |user| groups[:affected] << [i,user] }
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      ShortGuard.method(:report).super_method.call(data)
    end
  end
end
