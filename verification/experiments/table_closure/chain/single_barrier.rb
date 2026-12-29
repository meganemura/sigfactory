# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class SingleBarrier
    def self.classify(row,chosen)
      graph,ids,_,_,missing = row
      model = Minimum.new(graph)
      base = model.close([])
      known = model.close(chosen)
      (ids - missing).filter_map do |id|
        next unless model.forced.include?(id)
        edges = graph.rows.fetch(id)
        stops = edges.filter_map(&:stop)
        next unless stops.size == 1
        deps = model.inputs.fetch(id)
        kind = if edges.one?
                 :alone
               elsif deps.all? { base.include?(_1) }
                 :base
               elsif deps.all? { known.include?(_1) } &&
                     (!chosen.include?(id) || deps.all? { model.close(chosen - [id]).include?(_1) })
                 :paid
               end
        [id,[kind,stops.first]] if kind
      end.to_h
    end

    def self.groups(data)
      selected = nil
      PaidLimits.measure(data,nil) { |chosen| selected = chosen }
      data.map.with_index { |row,i| classify(row,selected.filter_map { |j,id| id if i == j }) }
    end

    def self.measure(data,groups,&keep)
      trial = data.zip(groups).map do |row,group|
        [*row.take(5),group.select { |_,entry| keep.call(*entry) }.transform_values { :trial }]
      end
      PaidLimits.measure(trial,:trial)
    end

    def self.trials(data,groups)
      cells = groups.flat_map(&:values)
      p cells.tally
      rows = %i[alone base paid].to_h { |k| [k,measure(data,groups) { |kind,_| kind == k }] }
      rows[:all] = measure(data,groups) { true }
      cells.map(&:last).uniq.each do |reason|
        rows[reason] = measure(data,groups) { |_,stop| stop == reason }
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::SingleBarrier.groups(data)
  Chain::PaidLimits.report(data, Chain::SingleBarrier.trials(data,groups), pairs.map(&:last))
end
