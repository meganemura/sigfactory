# frozen_string_literal: true

require_relative "terminal_contracts"
require_relative "gem_evidence"

module Chain
  class TerminalBodies < GemEvidence
    def self.shape(node)
      body = node.body
      return super unless body.is_a?(Prism::StatementsNode)
      return super unless body.body.last.is_a?(Prism::NilNode)
      parts = ResponseRoute.nodes(node)
      return super if parts.any? { |part| part.is_a?(Prism::ReturnNode) || part.is_a?(Prism::YieldNode) }
      return super if parts.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
      :nil_exit
    end

    def self.groups(row,run,root)
      reader = new(root)
      TerminalContracts.groups(row,run,root).filter_map do |token,origin|
        next unless origin == :other_gem
        sig,shape = reader.inspect_token(token)
        [token, sig == :concrete ? :signature : shape || :unavailable]
      end.to_h
    end

    def self.trials(data,groups)
      p groups.flat_map(&:values).tally
      rows = { nil_exit: [:nil_exit], signature: [:signature], sends: [:send],
               control: %i[expression explicit compound], remaining: %i[read indirect unavailable] }
      rows.transform_values { |kinds| PaidLimits.measure(OriginLimits.grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::TerminalBodies.groups(data[i],runs[i],pair.last) }
  Chain::PaidLimits.report(data, Chain::TerminalBodies.trials(data,groups), pairs.map(&:last))
end
