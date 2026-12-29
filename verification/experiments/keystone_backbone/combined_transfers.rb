# frozen_string_literal: true

require_relative "memo_boundary"
require_relative "block_results"

class CombinedTransfers < MemoBoundary
  RULES = %i[finder collection cache].freeze

  def options(node, rules)
    return unless node.is_a?(Prism::CallNode)
    return BlockResults.result(node, true) if node.block && rules.include?(:collection)
    lookup(node, false) if !node.block && rules.include?(:finder)
  end

  def compute(rules, nested: false)
    table = @finite.dup
    loop do
      before = table.size
      @rows.each do |id, edges|
        next if table.key?(id)
        values = edges.map do |e|
          node = @expressions[e]
          if e.stop == :memoization && rules.include?(:cache)
            if nested && @eligible[e]
              @chosen[e] || options(node.value, rules)
            else
              @chosen[e]
            end
          elsif e.stop == :complex_call && node.block && rules.include?(:collection)
            BlockResults.result(node, true)
          elsif e.stop == :external_call && rules.include?(:finder)
            lookup(node, false)
          else
            edge_domain(e, table, :ordinary)
          end
        end
        table[id] = values.flatten.uniq unless values.include?(nil)
      end
      return table if before == table.size
    end
  end

  def audit(c)
    measure(Hash.new(0)) { |selected, eligible| @chosen, @eligible = selected, eligible }
    tables = {}
    (0..3).each do |size|
      RULES.combination(size) do |rules|
        table = tables[rules] = compute(rules)
        prior = rules.flat_map { |rule| tables.fetch(rules - [rule]).keys }.to_set
        c[[rules, :one]] += table.values.count(&:one?)
        c[[rules, :multiple]] += table.values.count { |v| v.size > 1 }
        c[[rules, :exclusive]] += table.keys.count { |id| !prior.include?(id) } unless rules.empty?
      end
    end
    nested = compute(RULES, nested: true)
    { combined: tables.fetch(RULES), nested: nested }.each do |mode, table|
      c[[mode, :new]] += (table.keys - tables.fetch(RULES).keys).size
      table.each do |id, values|
        names = @scan.demands.fetch(id, Set.new)
        c[[mode, :demanded_multi]] += 1 if values.size > 1 && !names.empty?
        kept = values.reject { |v| v == "::Array" && !names.subset?(self.class.core.fetch(v)) }
        c[[mode, :empty]] += 1 if kept.empty?
        c[[mode, :fixed]] += 1 if kept.one?
        c[[mode, :gain]] += 1 if kept.one? && values.size > 1
        next if tables.fetch([:finder]).key?(id)
        c[[mode, :extra_multi]] += 1 if values.size > 1
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| CombinedTransfers.new(Input.read(root)).audit(counts) }
  p counts
end
