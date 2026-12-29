# frozen_string_literal: true

require_relative "short_guard"
require_relative "base_premises"

module Chain
  class FallbackAnchors < ShortGuard::Scan
    attr_reader :fallbacks

    def edge(target,kind,key,expr,requires = [])
      return super unless Prism::OrNode === expr
      @fallbacks ||= {}
      token = @fallbacks.size
      @fallbacks[token] = BasePremises.tags(expr.right)
      edge(target,kind,key,expr.left,requires + [:keep_truthy,[:or_left,token]])
      edge(target,kind,key,expr.right,requires + [[:or_right,token]])
    end

    def self.classify(edges,fallbacks)
      tokens = edges.flat_map { |e| e.requires.grep(Array).filter_map { |side,n| n if side == :or_left } }.uniq
      return if tokens.empty?
      kinds = tokens.map do |n|
        tags = fallbacks.fetch(n)
        next :unresolved unless tags
        next :missing unless edges.any? { |e| e.requires.include?([:or_right,n]) }
        tags == Set["nil"] ? :nil_only : :literal
      end.uniq
      kinds.one? ? kinds.first : :mixed
    end

    def self.report(pairs,projects)
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        table = ShortGuard.new(row).solve
        guards = table.guards.to_set
        row.first.rows.each do |id,edges|
          kind = classify(edges,scans[i].fallbacks)
          next unless kind
          status = guards.include?(id) ? :guard : table.values.key?(id) ? :retained : :removed
          groups[[kind,status]] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
