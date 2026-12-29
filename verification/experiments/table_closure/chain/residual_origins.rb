# frozen_string_literal: true

require_relative "residual_evidence"

module Chain
  class ResidualOrigins
    def self.trace(graph,raw,id)
      return [[id,0,:missing]] unless raw.sources.key?(id)
      queue = [id]
      seen = Set[id]
      roots = []
      queue.each do |key|
        raw.sources.fetch(key).each { |dep| queue << dep if seen.add?(dep) }
        edges = graph.rows.fetch(key,[]).reject { |e| e.kind == :gate }
        roots << [key,0,:empty] if edges.empty?
        edges.each_with_index do |e,j|
          next if raw.sources[key].include?(e.source) && !e.message && !e.requires.include?(:free_result)
          reason = e.stop || (e.requires.include?(:free_result) ? :call_result : :outside)
          roots << [key,j,reason]
        end
      end
      raise "leak mismatch" unless roots.size == seen.sum { |key| raw.leaks[key] }
      roots
    end

    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      singleton = Hash.new(0)
      sizes = Hash.new(0)
      ResidualEvidence.report(data,projects) do |i,id,raw,known,independent|
        roots = trace(data[i].first,raw,id)
        kinds = roots.map(&:last).uniq
        key = kinds.empty? ? :cycle : kinds.one? ? kinds.first : :mixed
        groups[key] << [i,id]
        sizes[roots.size] += 1
        singleton[[i,roots.first]] += 1 if roots.one?
        yield i,id,roots,known,independent,raw if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.sort_by { |_,ids| -ids.size }.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p sizes,singleton.values.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ResidualOrigins.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
