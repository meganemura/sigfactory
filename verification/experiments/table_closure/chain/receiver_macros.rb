# frozen_string_literal: true

require_relative "receiver_bodies"

module Chain
  class ReceiverMacros < ReceiverBodies
    def self.macro(calls,file,line)
      if calls.include?(:batch)
        text = File.readlines(file)[line-1]
        return :association if text.include?("generated_association_methods")
        return :attribute_batch if text.include?("generated_attribute_methods")
      end
      return :class_attribute if (calls & %i[class_attribute mattr_accessor cattr_accessor]).any?
      return :delegate if calls.include?(:delegate)
      return :proc if calls.include?(:proc)
      :other_call
    end

    def self.report(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      collect = lambda do |i,id,group,fees|
        next unless %i[direct chain].include?(group)
        shapes = fees.map do |token|
          owner,index, = JSON.parse(token.delete_prefix("review:"))
          key = runs[i][5].fetch(owner).fetch(index).first
          if data[i][2].include?(key)
            cache[[i,key]] ||= inspect_token(tables[i],dirs[i],key,gems[i])
          else
            :indirect
          end
        end
        groups[[group,shapes.uniq.sort]] << [i,id]
      end
      UpstreamContracts.report(data,runs,projects,on_routes: collect)
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ReceiverMacros.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
