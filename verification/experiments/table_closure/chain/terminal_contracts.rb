# frozen_string_literal: true

require_relative "external_pairs"

module Chain
  class TerminalContracts
    def self.groups(row,run,project)
      origins = OriginLimits.groups([row],[project]).first
      classify(row,run,origins)
    end

    def self.classify(row,run,origins)
      ExternalPairs.groups(row,run).filter_map do |token,kind|
        next unless kind == :no_path
        origin = origins.fetch(token)
        [token,OriginLimits::GENERATED.include?(origin) ? :generated : origin]
      end.to_h
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      counts.keys.to_h do |kind|
        [kind,PaidLimits.measure(OriginLimits.grant(data,groups,[kind]),nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::TerminalContracts.groups(data[i],runs[i],pair.last) }
  Chain::PaidLimits.report(data, Chain::TerminalContracts.trials(data,groups), pairs.map(&:last))
end
