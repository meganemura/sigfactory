# frozen_string_literal: true

require_relative "residual_blocks"
require_relative "joint_tails"

module Chain
  class BlockForwarding < JointTails
    def self.shape(body)
      return :other unless Prism::StatementsNode === body
      nodes = ResponseRoute.nodes(body)
      tail = body.body.last
      return :direct if Prism::YieldNode === tail && nodes.none? { |n| Prism::ReturnNode === n }
      return :yield_present if nodes.any? { |n| Prism::YieldNode === n }
      return :self if Prism::SelfNode === tail
      :other
    end

    def self.report(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      ResidualBlocks.report(pairs,projects) do |i,id,calls|
        next unless calls.all? { |call| ResidualBlocks.classify(call) == :call }
        candidates = calls.map do |call|
          name = call.name.to_s
          cache[[i,name]] ||= begin
            entries = Set.new
            tables[i].each_value do |mod|
              %w[methods own].each do |side|
                methods = mod.fetch(side)
                entries << methods[name] if methods.key?(name)
              end
            end
            entries.map do |info|
              next :unknown unless Array === info && info[2] == name && info.first&.match?(%r{\A/runbox/(app|gems)/})
              lookup(info,dirs[i],gems[i])
            end.to_set
          end
        end
        kind = if candidates.all? { |set| set == Set[:direct] } then :only_direct
               elsif candidates.all? { |set| set.include?(:direct) } then :possible_direct
               elsif candidates.all? { |set| set.intersect?(Set[:direct,:yield_present,:result,:wrapped,:unresolved]) } then :possible_yield
               elsif candidates.any? { |set| (set - %i[unknown unmatched]).empty? } then :no_body
               else :other end
        groups[kind] << [i,id]
        yield i,id,candidates if block_given? && kind == :possible_yield
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::BlockForwarding.report(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
