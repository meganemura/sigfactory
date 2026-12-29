# frozen_string_literal: true

require_relative "gap_partition"

module Chain
  module StopAncestry
    def self.roots(graph,targets)
      roots = {}
      targets.each do |id|
        roots[id] = graph.rows.fetch(id).filter_map(&:stop).map { |kind| [id,kind] }.to_set
      end
      loop do
        before = roots.values.sum(&:size)
        targets.each do |id|
          graph.rows.fetch(id).each do |edge|
            roots[id].merge(roots.fetch(edge.source)) if targets.include?(edge.source)
          end
        end
        break if roots.values.sum(&:size) == before
      end
      roots
    end

    def self.report(data,projects)
      rows = Hash.new { |h,k| h[k] = [Set.new,Set.new,{}] }
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          targets = GapPartition.partition(row,paid).fetch([:stop])
          model = Minimum.new(row.first)
          unknown = model.inputs.keys.to_set - model.close(paid)
          all = roots(row.first,unknown)
          targets.each do |id|
            origins = all.fetch(id)
            kinds = origins.map(&:last).uniq
            key = kinds.one? ? kinds.first : :mixed
            key = :outside_targets if kinds.empty?
            rows[key][origins.any? { |root,_| root == id } ? 0 : 1] << [i,id]
          end
        end
      end
      PaidLimits.report(data,rows,projects)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::StopAncestry.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
