# frozen_string_literal: true

require_relative "lookup_limits"
require_relative "signed_inputs"

module Chain
  class OwnerReturns
    def self.classify(modules,names,index)
      categories = LookupLimits.index(modules,names)
      evidence = Hash.new { |h,k| h[k] = Set.new }
      modules.each do |owner,row|
        %w[methods own].each do |side|
          row.fetch(side,{}).to_h.each_key do |name|
            next unless categories[name] == :opaque
            evidence[name] << index.signed?(["::" + owner.delete_prefix("::"),side == "own",name])
          end
        end
      end
      categories.to_h do |name,kind|
        status = if kind != :opaque
                   :outside
                 elsif !evidence[name].include?(true)
                   :none_signed
                 elsif evidence[name].include?(false)
                   :some_signed
                 else
                   :all_signed
                 end
        [name,status]
      end
    end

    def self.groups(runs,pairs,index)
      filter = ->(modules,names) { classify(modules,names,index) }
      runs.zip(pairs).map do |run,(_,project)|
        LookupLimits.classify(run,project,signatures: filter).transform_values do |pairs_for_target|
          pairs_for_target.reject { |_,kind| kind == :outside }
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  index = Chain::SignedInputs.load(ARGV.shift)
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::OwnerReturns.groups(runs,pairs,index)
  Chain::PaidLimits.report(data, Chain::LookupLimits.trials(data,groups), pairs.map(&:last))
end
