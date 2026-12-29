# frozen_string_literal: true

require_relative "residual_origins"
require_relative "binding_origins"

module Chain
  class ResidualFormals < BindingOrigins
    def owners
      result = {}
      defs.each do |key,nodes|
        next unless nodes.one?
        nodes.first.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          result[parameter_id(key,param.name)] = [key,param.type]
        end
      end
      result
    end

    def self.report(data,pairs,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      bundles = Hash.new { |h,k| h[k] = Set.new }
      scans = pairs.map { |root,_| scan = new; [scan.index(root),scan.owners,scan] }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.any? && edges.all? { |e| e.last == :parameter_shape }
        forms,owners, = scans[i]
        keys = edges.map(&:first).uniq
        kinds = keys.map { |key| forms.fetch(key,:unknown) }.uniq
        groups[kinds.one? ? kinds.first : :mixed] << [i,id]
        keys.each do |key|
          owner,type = owners.fetch(key)
          next if %i[rest keyword_rest block].include?(forms[key])
          bundles[[i,owner]] << [key,type]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p bundles.values.map(&:size).tally
      multi = bundles.select { |_,entries| entries.size > 1 }
      roots = multi.flat_map { |(i,_),entries| entries.map { |key,_| [i,key] } }.to_set
      p CohortCurve.counts(roots,masks),multi.values.flat_map { |entries| entries.map(&:last) }.tally
      yield multi,scans if block_given?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ResidualFormals.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs,pairs.map(&:last))
end
