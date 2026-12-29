# frozen_string_literal: true

require_relative "external_pairs"

module Chain
  class WidePaths
    ROOTS = {
      ["::ActionController::StrongParameters",false,"params"] => :parameters,
      ["::ActiveModel::Validations",false,"errors"] => :errors
    }.freeze

    def self.groups(row,run)
      ExternalPairs.groups(row,run).select { |_,k| k == :wide }.to_h do |token,_|
        owner = JSON.parse(token.delete_prefix("external:")).first
        [token,ROOTS.fetch(owner,:remaining)]
      end
    end

    def self.trials(data,runs,groups)
      rows = {}
      %i[parameters errors remaining].each do |kind|
        plans = runs.zip(groups).map { |run,group| GeneratorPaths.keys(run,group,[kind],first: false) }
        p [kind,plans.sum(&:size),plans.sum { |r| r.values.sum { _1.last.size } }]
        relaxed = RootLimits.relax(data,plans,:generated)
        rows[:"#{kind}_checks"] = PaidLimits.measure(relaxed,nil)
        rows[:"#{kind}_both"] = PaidLimits.measure(OriginLimits.grant(relaxed,groups,[kind]),nil)
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |_,i| Chain::WidePaths.groups(data[i],runs[i]) }
  Chain::PaidLimits.report(data, Chain::WidePaths.trials(data,runs,groups), pairs.map(&:last))
end
