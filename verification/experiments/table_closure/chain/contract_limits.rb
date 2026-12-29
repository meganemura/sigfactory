# frozen_string_literal: true

require_relative "root_limits"
require_relative "signed_inputs"

module Chain
  class ContractLimits < RootLimits
    def self.origin(token,index)
      owner = JSON.parse(token.delete_prefix("external:")).first
      name, _, method = owner
      return :signature_candidate if index.signed?(owner)
      case name.split("::")[1]
      when "ActionController" then method == "params" ? :params : :controller
      when "ActiveRecord" then :record
      when "ActiveModel" then :model
      else :other
      end
    end

    def self.classify(run,index)
      groups(run).filter_map do |id,(kind,keys)|
        next unless kind == :contract
        classes = run[5].fetch(id).map { origin(_1.first,index) }.uniq
        [id,[classes.one? ? classes.first : :mixed,keys]]
      end.to_h
    end
  end
end

if $PROGRAM_NAME == __FILE__
  index = Chain::SignedInputs.load(ARGV.shift)
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = runs.map { Chain::ContractLimits.classify(_1,index) }
  Chain::PaidLimits.report(data, Chain::ContractLimits.trials(data,groups), pairs.map(&:last))
end
