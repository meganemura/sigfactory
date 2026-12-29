# frozen_string_literal: true

require_relative "memo_receivers"

module Chain
  class ParamsSteps
    def self.report(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      messages = Hash.new(0)
      MemoReceivers.measure(data,runs,projects,tables,dirs,gems) do |i,id,fees,shapes|
        next unless shapes.all? { |shape,_| shape == :params_with_passthrough }
        paths = fees.map do |token|
          owner,index,step = JSON.parse(token.delete_prefix("review:"))
          runs[i][5].fetch(owner).fetch(index).last.take(step+1)
        end
        paths.map(&:first).uniq.each { |name| messages[name] += 1 }
        next_steps = paths.select { |path| path.size > 1 }.map(&:first).uniq.sort
        matches = paths.all? do |path|
          _,key,info = FieldLookup.first(tables[i],["::ActionController::Parameters",false,path.first])
          key && info.last == path.first
        end
        groups[[matches,paths.map(&:size).max,next_steps]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p messages
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ParamsSteps.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
