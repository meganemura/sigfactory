# frozen_string_literal: true

require_relative "opaque_receivers"

module Chain
  class OpaqueChains
    def self.path(call)
      nodes = [call]
      nodes.unshift(nodes.first.receiver) while Prism::CallNode === nodes.first.receiver
      nodes
    end

    def self.report(pairs,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      depths = Hash.new(0)
      prefixes = Hash.new { |h,k| h[k] = Set.new }
      OpaqueReceivers.report(pairs,projects,tables) do |i,id,calls,scan,category|
        next unless category == :send
        paths = calls.map { |call| path(call) }.select { |nodes| nodes.size >= 3 }
        next if paths.empty?
        depths[paths.map(&:size).max] += 1
        forms = paths.map do |nodes|
          form,_ = OpaqueReceivers.receiver(nodes.first,scan.lexical(nodes.last))
          prefixes[[form,nodes.first.name]] << [i,id]
          form
        end.uniq
        groups[forms.one? ? forms.first : :mixed] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p depths,prefixes.values.map(&:size).sort.reverse.first(10)
    end
  end
end
if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::OpaqueChains.report(triples.map { _1.take(2) },triples.map { _1[1] },tables)
end
