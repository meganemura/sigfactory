# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class ScoreProvenance
    def initialize(row,paid)
      @graph,_,extra,fees = row
      @memo = paid.to_h do |id|
        kind = fees.include?(id) ? :review : extra.include?(id) ? :external : :slot
        [id,[Set[kind],Set.new]]
      end
    end

    def trace(id)
      @memo[id] ||= begin
        tags = Set.new
        types = Set.new
        @graph.rows.fetch(id).each do |e|
          raise "Unresolved" if e.stop || e.message
          tags << :premise unless e.requires.empty?
          tags << :conversion if e.requires.include?(:free_result)
          if e.source
            deps,values = trace(e.source)
            tags.merge(deps)
            types.merge(values) unless e.kind == :gate || e.requires.include?(:free_result)
          elsif Graph.exact?(e.literal)
            types << e.literal
          else
            tags << :opaque
          end
        end
        [tags,types]
      end
    end

    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      widths = Hash.new(0)
      pairs = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if i == app }.to_set
          model = Minimum.new(row.first)
          trace = new(row,paid)
          ((model.close(paid) - paid) & (row[1] - row[4])).each do |id|
            tags,types = trace.trace(id)
            widths[types.size] += 1 if tags.subset?(Set[:premise])
            pairs[types.subset?(Set["true","false","bool"]) ? :boolean : types.include?("nil") ? :nullable : :other] += 1 if tags.subset?(Set[:premise]) && types.size > 1
            groups[tags.to_a.sort] << [i,id]
          end
        end
      end
      p widths,pairs
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |tags,keys| p [tags,CohortCurve.counts(keys,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ScoreProvenance.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
