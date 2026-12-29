# frozen_string_literal: true

require_relative "residual_tails"

module Chain
  class MultipleResults < JointTails
    def self.shape(body)
      shape = super
      return BasePremises.tags(body) if shape == :literal
      return shape unless shape == :call
      call = body.body.last
      [:send,call.name]
    end

    def self.category(results)
      return :missing if results.empty? || results.any? { |r| %i[unknown unmatched].include?(r) }
      return :different if results.uniq.size > 1
      case results.first
      when Set then :literal
      when Array then :same_send
      else :same_form end
    end

    def self.report(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      caches = tables.map { {} }
      ResidualSends.report(pairs,projects,tables) do |i,id,calls,index,status|
        next unless status == :multiple
        unresolved = Set.new
        states = calls.map do |call|
          entries = index.fetch(call.name.to_s).uniq
          results = entries.map { |info| caches[i][info] ||= lookup(info,dirs[i],gems[i]) }
          entries.zip(results).each { |info,r| unresolved << info if r == :unmatched }
          category(results)
        end
        key = %i[missing different same_form same_send literal].find { |k| states.include?(k) }
        groups[key] << [i,id]
        yield i,id,unresolved if block_given? && key == :missing
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p caches.flat_map(&:values).map { |v| Array === v ? :send : Set === v ? :literal : v }.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::MultipleResults.report(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
