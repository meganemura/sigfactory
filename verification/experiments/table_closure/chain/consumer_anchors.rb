# frozen_string_literal: true

require_relative "syntax_exits"
require_relative "guard_table"

module Chain
  class ConsumerAnchors
    def initialize(row)
      @table = GuardTable.new(row)
      @users = Hash.new { |h,k| h[k] = Set.new }
      @table.sources.each { |id,deps| deps.each { |dep| @users[dep] << id } }
    end

    def reach(start,links,blocked)
      seen = Set.new
      queue = start.to_a
      until queue.empty?
        key = queue.pop
        next if key == blocked || !seen.add?(key)
        queue.concat(links.fetch(key,[]).to_a)
      end
      seen
    end

    def classify(id)
      downstream = reach(@users[id],@users,id)
      return :unused if downstream.empty?
      upstream = reach(downstream,@table.sources,id)
      tags = upstream.flat_map { |key| @table.values.fetch(key).to_a }.to_set
      return :unanchored if tags.empty?
      tags.delete("nil")
      return :nil_only if tags.empty?
      tags = tags.map { |tag| %w[true false bool].include?(tag) ? "bool" : tag }.uniq
      tags.one? ? :single : :multiple
    end

    def self.report(data,roots,projects)
      models = data.map { |row| new(row) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      SyntaxExits.report(data,roots,projects,detail: :sites) do |i,id,label|
        next unless label[1] == 1
        groups[models[i].classify(id)] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(3).to_a
  runs = pairs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ConsumerAnchors.report(data,pairs.map(&:first),pairs.map(&:last))
end
