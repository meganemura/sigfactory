# frozen_string_literal: true

require_relative "joint_opaque"

module Chain
  class ArgumentCeiling
    def self.residual(entries)
      entries.values.map do |list|
        list.count { |info| info == 0 }
      end.max
    end

    def self.report(data,runs,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      collect = lambda do |i,id,entries|
        groups[[residual(entries),2].min] << [i,id]
      end
      JointDefinitions.report(data,runs,projects,tables,opaque: collect)
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ArgumentCeiling.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,triples.map { _1[1] },tables)
end
