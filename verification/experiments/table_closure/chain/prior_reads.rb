# frozen_string_literal: true

require_relative "shared_reads"

module Chain
  class PriorReads
    def self.prior(node,call)
      return false unless Prism::StatementsNode === node.body
      node.body.body.each do |stmt|
        return false if ResponseRoute.nodes(stmt).include?(call)
        next unless Prism::CallNode === stmt && !stmt.safe_navigation? && !stmt.attribute_write?
        recv = stmt.receiver
        return true if Prism::LocalVariableReadNode === recv && recv.name == call.receiver.name && stmt.name != call.name
      end
      false
    end

    def self.report(pairs,projects = pairs.map(&:last))
      hits = Set.new
      owners = {}
      SharedReads.report(pairs,projects) do |i,id,requests,scan,map|
        owners[i] ||= scan.defs.values.flatten.each_with_object({}.compare_by_identity) do |node,h|
          ResponseRoute.nodes(node).grep(Prism::CallNode).each { |call| h[call] = node }
        end
        requests.each do |req|
          call = scan.call_sites(req)&.last
          next unless map[call] == :stable
          hits << [i,id] if prior(owners[i].fetch(call),call)
        end
      end
      p CohortCurve.counts(hits,CohortCurve.masks(hits,projects))
    end
  end
end

Chain::PriorReads.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
