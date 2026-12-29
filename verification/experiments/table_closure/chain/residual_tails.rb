# frozen_string_literal: true

require_relative "residual_sends"
require_relative "joint_tails"

module Chain
  class ResidualTails < JointTails
    def self.shape(body)
      return :control if super == :control
      tail = body.body.last if Prism::StatementsNode === body
      if Prism::CallNode === tail
        return :constructor if tail.name == :new && [Prism::ConstantReadNode,Prism::ConstantPathNode].any? { |k| k === tail.receiver }
        return [:forward,tail.name.to_s] unless tail.safe_navigation? || tail.attribute_write?
      end
      return tail&.type || body&.type || :empty if super == :other
      super
    end

    def self.follow(name,index,dir,gems,cache)
      seen = Set.new
      while seen.add?(name)
        entries = index[name]
        return [:ambiguous,seen.size] unless JointDefinitions.status(entries,name) == :single
        shape = cache[name] ||= lookup(entries.first,dir,gems)
        return [shape,seen.size] unless Array === shape
        name = shape.last
      end
      [:cycle,seen.size]
    end

    def self.report(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      caches = tables.map { {} }
      depths = Hash.new(0)
      ResidualSends.report(pairs,projects,tables) do |i,id,calls,index,status|
        next unless status == :single
        trails = calls.map { |call| follow(call.name.to_s,index,dirs[i],gems[i],caches[i]) }
        depths[trails.map(&:last).max] += 1
        outcomes = trails.map(&:first).uniq
        groups[outcomes.one? ? outcomes.first : :mixed] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p depths
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ResidualTails.report(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
