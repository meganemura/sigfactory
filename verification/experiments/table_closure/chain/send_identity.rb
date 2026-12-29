# frozen_string_literal: true

require_relative "shared_reads"

module Chain
  class SendIdentity
    def self.shape(node)
      return :writer if node.attribute_write?
      return :safe if node.safe_navigation?
      return :block if node.block
      return :tap if node.name == :tap
      return :new if node.name == :new
      return :implicit unless node.receiver
      return :constant if [Prism::ConstantReadNode,Prism::ConstantPathNode].any? { |k| k === node.receiver }
      :other
    end

    def self.report(pairs,projects = pairs.map(&:last))
      groups = Hash.new { |h,k| h[k] = Set.new }
      producers = {}.compare_by_identity
      consumers = {}.compare_by_identity
      SharedReads.report(pairs,projects,select: :send) do |i,id,requests,scan,map|
        shapes = requests.filter_map do |request|
          call = scan.call_sites(request)&.last
          next unless map[call] == :send
          node = call.receiver
          (producers[node] ||= Set.new) << [i,id]
          (consumers[node] ||= {}.compare_by_identity)[call] = call.name
          shape(node)
        end
        key = %i[writer safe block tap new implicit constant other].find { |s| shapes.include?(s) }
        groups[key] << [i,id]
        yield i,id,requests,scan,map,key if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p producers.values.map(&:size).tally
      shared = producers.select { |_,ids| ids.size > 1 }
      p shared.keys.map { |node| [consumers[node].size,consumers[node].values.uniq.size] }.tally
      p CohortCurve.counts(shared.values.reduce(Set.new,:|),masks)
    end
  end
end

Chain::SendIdentity.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
