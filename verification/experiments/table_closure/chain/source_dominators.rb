# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class SourceDominators
    # Super-source edges enter every forced input. Use only reachable
    # predecessors for dominators. Independently replay AND readiness.
    def self.analyze(model,targets)
      children = Hash.new { |h,k| h[k] = [] }
      model.inputs.each { |key,deps| deps.each { |dep| children[dep] << key } }
      dom = {}
      queue = model.forced.to_a
      queue.each { |key| dom[key] = Set[key] }
      queue.each do |v|
        children[v].each do |w|
          next if model.forced.include?(w)
          new_set = dom.key?(w) ? (dom[w] & dom[v]) : dom[v].dup
          new_set << w
          next if dom[w] == new_set
          dom[w] = new_set
          queue << w
        end
      end
      counts = Hash.new(0)
      targets.each { |key| dom[key]&.each { |v| counts[v] += 1 unless v == key } }
      base = model.close([])
      need = model.inputs.to_h { |key,deps| [key,deps.count { |dep| !base.include?(dep) }] }
      counts.map do |v,n|
        left = {}
        ready = [v]
        ready.each do |src|
          children[src].each do |dst|
            next if dst == v || model.forced.include?(dst) || base.include?(dst)
            left[dst] = left.fetch(dst,need[dst])-1
            ready << dst if left[dst].zero?
          end
        end
        [v,n,ready.drop(1).count { |dst| targets.include?(dst) }]
      end
    end

    def self.report(data)
      totals = Hash.new(0)
      rows = data.flat_map do |g,ids,extra,fees,missing,_|
        model = Minimum.new(g)
        targets = (ids-missing).to_set & model.inputs.keys
        totals[:eligible] += targets.size
        totals[:direct] += (targets & model.forced).size
        analyze(model,targets).map do |v,n,gain|
          kind = extra.include?(v) ? :external : fees.include?(v) ? :review : v[0]
          [kind,n,gain]
        end
      end
      p totals, rows.sort_by { |kind,n,gain| [-n,-gain,kind.to_s] }.take(20)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::SourceDominators.report(data)
end
