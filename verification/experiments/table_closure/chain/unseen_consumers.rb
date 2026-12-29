# frozen_string_literal: true

require_relative "single_barrier"

module Chain
  class UnseenConsumers < SingleBarrier
    def self.classify(row,chosen)
      graph,ids,_,_,missing = row
      model = Minimum.new(graph)
      consumers = Hash.new { |h,k| h[k] = Set.new }
      (ids - missing).each do |target|
        model.inputs.fetch(target,[]).each { |input| consumers[input] << target }
      end
      super.filter_map do |id,(_,stop)|
        next unless stop == :no_visible_call
        users = consumers[id]
        kind = if chosen.include?(id)
                 :chosen
               elsif users.empty?
                 :unused
               elsif users.all? { model.forced.include?(_1) }
                 :blocked
               elsif users.size == 1
                 :single
               else
                 :shared
               end
        [id,[kind,users.size]]
      end.to_h
    end

    def self.trials(data,groups)
      cells = groups.flat_map(&:values)
      p cells.tally
      cells.map(&:first).uniq.to_h do |kind|
        [kind,measure(data,groups) { |k,_| k == kind }]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::UnseenConsumers.groups(data)
  Chain::PaidLimits.report(data, Chain::UnseenConsumers.trials(data,groups), pairs.map(&:last))
end
