# frozen_string_literal: true

require_relative "memo_receivers"

module Chain
  class ReceiverChecks < MemoReceivers
    def self.classify_body(body,tree)
      if kind(body) == :memo_new
        name = body.body.last.value.receiver.slice
        return [:constructor,name]
      end
      shape = super
      return [:params,"::ActionController::Parameters"] if Array === shape && shape.first == :params_with_passthrough
      :outside
    end

    def self.report(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      checks = Hash.new { |h,k| h[k] = Set.new }
      reviews = Hash.new { |h,k| h[k] = Set.new }
      measure(data,runs,projects,tables,dirs,gems) do |i,id,fees,shapes|
        family = shapes.map(&:first).uniq
        next unless family.one?
        key = family.first
        groups[key] << [i,id]
        fees.each do |token|
          owner,index,step = JSON.parse(token.delete_prefix("review:"))
          checks[key] << [i,owner,index]
          reviews[key] << [i,owner,index,step]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each do |key,ids|
        p [key,CohortCurve.counts(ids,masks),checks[key].size,reviews[key].size,
           reviews[key].count { |r| r.last > 0 }]
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ReceiverChecks.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
