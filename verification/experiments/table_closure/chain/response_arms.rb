# frozen_string_literal: true

require_relative "callback_bodies"

module Chain
  class ResponseArms < CallbackBodies
    def self.arms(call)
      block = call.block
      return [:complex] unless Prism::BlockNode === block && block.body && !call.arguments
      params = block.parameters
      return [:complex] unless Prism::BlockParametersNode === params
      args = params.parameters&.compact_child_nodes
      return [:complex] unless args&.one? && Prism::RequiredParameterNode === args.first
      return [:complex] unless Prism::StatementsNode === block.body
      block.body.body.map do |arm|
        next :complex unless Prism::CallNode === arm && !arm.safe_navigation? && !arm.arguments
        receiver = arm.receiver
        next :complex unless Prism::LocalVariableReadNode === receiver && receiver.name == args.first.name && receiver.depth.zero?
        next :bare unless arm.block
        next :variant unless Prism::BlockNode === arm.block && !arm.block.parameters
        body = arm.block.body
        next :empty unless body
        next :complex unless Prism::StatementsNode === body
        last = body.body.last
        next :expression unless Prism::CallNode === last && !last.receiver
        %i[render head redirect_to].include?(last.name) ? last.name : :other_send
      end
    end

    def classify_result(edges)
      family,status = super
      return [:other,:deferred] unless family == :format && status == :pinned
      kinds = edges.select(&:stop).flat_map { |e| self.class.arms(@calls.fetch(e)) }
      [:format,kinds.uniq.sort]
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::ResponseArms.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  scans.each_with_index { |scan,i| scan.setup(*pairs[i]) }
  Chain::ResponseArms.report(data,scans)
end
