# frozen_string_literal: true

require_relative "model_actuals"

module Chain
  class EntrySupport
    def self.propagate(row,seeds)
      table = GuardTable.new(row)
      graph = row.first
      support = seeds.to_h { |id| [id,Set[id]] }
      loop do
        before = support.size
        table.sources.each do |id,deps|
          next if support.key?(id) || deps.empty? || table.leaks[id].positive? || table.values[id].any?
          next if graph.rows.fetch(id).any? { |edge| edge.kind == :gate }
          next unless deps.all? { |dep| support.key?(dep) }
          support[id] = deps.reduce(Set.new) { |set,dep| set | support.fetch(dep) }
        end
        return support if before == support.size
      end
    end

    def self.report(data,pairs,dirs,projects)
      groups = data.map.with_index { |row,i| ModelActuals.new.analyze(pairs[i].first,row,dirs[i]) }
      base,followers = PaidLimits.measure(data,nil,reserved:4)
      known = base | followers
      all = data.flat_map.with_index { |row,i| row[1].grep_v(/^m:.*#initialize$/).map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(all,projects)
      [[:unknown],%i[unknown partial no_site unsupported]].each do |kinds|
        guards = Set.new
        targets = Set.new
        sizes = []
        data.each_with_index do |row,i|
          seeds = groups[i].keys.select { |id| kinds.include?(groups[i][id]) && !known.include?([i,id]) }
          support = propagate(row,seeds)
          seeds.each { |id| guards << [i,id] }
          support.each_key { |id| targets << [i,id] }
          sizes.concat(support.values.flat_map(&:to_a).tally.values)
        end
        p guards: guards.size, supported: targets.size, outside: CohortCurve.counts(targets-known,masks), sizes: sizes.tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(3).map { |root,project,_| [root,project] }
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntrySupport.report(data,pairs,ARGV.each_slice(3).map(&:last),pairs.map(&:last))
end
