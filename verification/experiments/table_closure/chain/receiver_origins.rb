# frozen_string_literal: true

require_relative "producer_limits"

module Chain
  class ReceiverOrigins < ProducerLimits
    def self.origin(call)
      receiver = call.receiver
      chain = false
      while receiver.is_a?(Prism::CallNode)
        chain = true
        receiver = receiver.receiver
      end
      case receiver
      when nil, Prism::SelfNode then chain ? :self_chain : :self
      when Prism::ConstantReadNode, Prism::ConstantPathNode then chain ? :constant_chain : :constant
      when Prism::LocalVariableReadNode then :local
      when Prism::InstanceVariableReadNode then :field
      else :expression
      end
    end

    def self.groups(root,project,ids)
      candidates = super.select { |_,kind| kind == :receiver }
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless candidates.key?(id)
        origins = producer(nodes.first,*key.take(2),{}) { |calls| calls.map { origin(_1) }.uniq }
        [id,origins.one? ? origins.first : :mixed]
      end.to_h
    end

    def self.trials(data,groups)
      p groups.flat_map(&:values).tally
      groups.flat_map(&:values).uniq.to_h do |kind|
        [kind,PaidLimits.measure(OutcomeLimits.grant(data,groups,[kind]),nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ReceiverOrigins.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::ReceiverOrigins.trials(data,groups), pairs.map(&:last))
end
