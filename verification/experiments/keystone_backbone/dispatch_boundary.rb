# frozen_string_literal: true

require_relative "finder_population"

class DispatchBoundary < FinderPopulation
  def sends(id, seen = Set.new)
    return [] unless seen.add?(id)
    @rows.fetch(id, []).flat_map do |e|
      next [] unless e.source
      next [e] if e.message && !@closed[e.source]
      dest = e.message ? "m:#{@closed.fetch(e.source).type}##{e.message}" : e.source
      sends(dest, seen)
    end
  end

  def resolve(table, edge)
    receivers = table[edge.source]
    return unless receivers
    targets = receivers.map { |owner| table["m:#{owner}##{edge.message}"] }
    targets.flatten.uniq unless targets.include?(nil)
  end

  def expand(initial)
    table = initial.dup
    loop do
      before = table.size
      @rows.each do |id, edges|
        next if table.key?(id)
        inputs = edges.map do |e|
          if e.message && !@closed[e.source]
            resolve(table, e)
          else
            edge_domain(e, table, :ordinary)
          end
        end
        table[id] = inputs.flatten.uniq unless inputs.include?(nil)
      end
      return table if before == table.size
    end
  end

  def audit(c)
    req = demands(:all)
    f = models(:none, wide: true)
    targets = @ids.select { |id| !req[id].empty? && f[id].include?(:other1) && blockers(id) == [:dispatch] }
    c[:sites] += targets.size
    targets.each do |id|
      edges = sends(id)
      raise if edges.empty?
      kinds = edges.map { |e| e.source[0] }.uniq
      c[kinds.one? ? kinds.first : :mixed] += 1
      c[:visible] += 1 if edges.all? { |e| @owners.key?(e.message) }
      c[:possible] += 1 if edges.all? do |e|
        @owners.fetch(e.message, []).any? { |key| @finite.key?(@scan.method_id(key)) }
      end
    end
    { base: @finite, finder: closure }.each do |mode, initial|
      table = expand(initial)
      c[[mode, :fixed]] += table.values.count(&:one?)
      c[[mode, :new]] += table.size - initial.size
      @rows.each do |id, row|
        edges = row.select { |e| e.message && !@closed[e.source] }
        next if edges.empty? || initial.key?(id)
        c[[mode, :population]] += 1
        next unless edges.all? { |e| table.key?(e.source) }
        c[[mode, :known]] += 1
        c[[mode, :several]] += 1 if edges.any? { |e| table[e.source].size > 1 }
      end
      targets.each do |id|
        edges = sends(id)
        next unless edges.all? { |e| table.key?(e.source) }
        c[[mode, :bounded]] += 1
        c[[mode, :choice]] += 1 if edges.any? { |e| table[e.source].size > 1 }
        c[[mode, :resolved]] += 1 if table.key?(id)
      end
      (table.keys - initial.keys).each do |id|
        values = table[id]
        next if values.one?
        c[[mode, :multi]] += 1
        kept = values.reject { |v| %w[nil ::Array ::Hash].include?(v) && !req[id].subset?(self.class.core.fetch(v)) }
        c[[mode, :gain]] += 1 if kept.one?
        c[[mode, :empty]] += 1 if kept.empty?
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| DispatchBoundary.new(Input.read(root)).audit(counts) }
  p counts
end
