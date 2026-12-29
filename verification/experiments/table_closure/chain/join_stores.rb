# frozen_string_literal: true

require_relative "join_sites"

module Chain
  class JoinStores < Source
    def index_writes(tree)
      scan(tree)
      writes = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |key,nodes|
        next if key[1]
        nodes.each do |node|
          ResponseRoute.nodes(node).each do |n|
            next unless n.type.to_s.match?(/\Ainstance_variable_.*(write|target)_node\z/)
            writes[field(key,n.name)] << n
          end
        end
      end
      writes
    end

    def self.report(data,pairs,projects)
      indexes = pairs.map { |root,_| new.index_writes(Prism.parse(Input.read(root)).value) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      rows = {}
      JoinSites.report(data,pairs,projects) do |i,id,key,kind,_|
        next unless kind == :field
        stores = indexes[i][key]
        tags = stores.map { |n| BasePremises.tags(n.value) if Prism::InstanceVariableWriteNode === n }
        rows[[i,key]] = [stores.size,tags.compact.size]
        category = if stores.empty? then :missing
                   elsif stores.any? { |n| !(Prism::InstanceVariableWriteNode === n) } then :compound
                   elsif stores.one? then :single
                   else :multiple end
        groups[category] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p rows.values.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::JoinStores.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs,pairs.map(&:last))
end
