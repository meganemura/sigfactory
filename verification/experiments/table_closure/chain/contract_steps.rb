# frozen_string_literal: true

require_relative "contract_limits"

module Chain
  class ContractSteps < ContractLimits
    def self.split(run, index)
      classify(run,index).to_h do |id,(kind,keys)|
        requests = run[5].fetch(id)
        category = case kind
                   when :other
                     owners = requests.map { JSON.parse(_1.first.delete_prefix("external:")).first }
                     owners.all? { _1[1] } ? :class_send : :instance_or_mixed
                   when :params
                     requests.all? { _1.last == ["permit"] } ? :permit : :open_value
                   else kind
                   end
        first = requests.each_with_index.map { |r,i| PathPrice.keys(id,i,r,false).first }
        [id,[category,keys,first]]
      end
    end

    def self.by_step(data, groups)
      p groups.flat_map { _1.values.map(&:first) }.tally
      trials = %i[class_send instance_or_mixed permit open_value].to_h do |kind|
        [kind, PaidLimits.measure(relax(data,groups,kind),nil)]
      end
      first = groups.map { |rows| rows.transform_values { |kind,_,keys| [kind,keys] } }
      %i[all open_value record].each do |kind|
        trials[:"first_#{kind}"] = PaidLimits.measure(relax(data,first,kind),nil)
      end
      trials
    end
  end
end

if $PROGRAM_NAME == __FILE__
  index = Chain::SignedInputs.load(ARGV.shift)
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = runs.map { Chain::ContractSteps.split(_1,index) }
  Chain::PaidLimits.report(data, Chain::ContractSteps.by_step(data,groups), pairs.map(&:last))
end
