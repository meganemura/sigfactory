# frozen_string_literal: true

require_relative "joint_definitions"

module Chain
  class JointOpaque
    def self.reasons(info,name)
      return [:hidden] if info.nil?
      return [:no_location] unless Array === info && String === info.first
      path = info.first
      flags = []
      flags << :name if info[2] != name
      unless path.match?(%r{\A/runbox/(app|gems)/})
        flags << (path.start_with?("<internal:") ? :internal : :outside)
      end
      flags
    end

    def self.report(data,runs,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      collect = lambda do |i,id,entries|
        flags = entries.flat_map { |name,list| list.flat_map { |info| reasons(info,name) } }.uniq.sort
        matched = entries.all? { |name,list| list.any? { |info| reasons(info,name).empty? } }
        groups[[flags,matched]] << [i,id]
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
  Chain::JointOpaque.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,triples.map { _1[1] },tables)
end
