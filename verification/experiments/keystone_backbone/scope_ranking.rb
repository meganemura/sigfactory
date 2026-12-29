# frozen_string_literal: true

require_relative "inherited_fields"
require_relative "../table_closure/chain/exits"

class ScopeRanking < InheritedFields
  class ExitScan < Chain::Exits
    include FieldDomains::Containers
    include FieldOrigins::Constructors
  end

  def initialize(source)
    super
    @exit_scan = ExitScan.new.initialize_mode(%i[branch short_circuit receiver])
    @exit_scan.scan(Prism.parse(source).value)
    @exit_scan.build
    @exit_rows = @exit_scan.exits.rows
  end

  def exit_table
    table = @finite.dup
    loop do
      before = table.size
      @rows.each do |id, row|
        next if table.key?(id)
        expanded = row.any? { |e| e.stop == :control_flow }
        if expanded
          next unless %i[early rescue].include?(@exit_scan.classification[id])
          row = @exit_rows.fetch(id)
        end
        values = row.map do |e|
          if expanded && (label = @exit_scan.constructors[e] || @exit_scan.containers[e])
            [label]
          else
            edge_domain(e, table, :ordinary)
          end
        end
        table[id] = values.flatten.uniq unless values.include?(nil)
      end
      return table if table.size == before
    end
  end

  def scoped(call)
    return unless call&.name == :find && call.receiver.is_a?(Prism::CallNode)
    scope = call.receiver
    model = constant(scope.receiver)
    return unless @models.include?(model) && @base.include?(model)
    return unless %i[active active_bots accessable_or_published].include?(scope.name)
    [model, "::Array"]
  end

  def measure(c)
    f = models(:none, wide: true)
    table = exit_table
    req = demands(:all)
    c[:exit_fixed] += table.values.count(&:one?)
    sources_seen = Set.new
    @ids.each do |id|
      next if req[id].empty? || !f[id].include?(:other1)
      if blockers(id) == [:control_flow]
        c[:control] += 1
        c[:control_finite] += 1 if table.key?(id)
        c[:control_one] += 1 if table[id]&.one?
      end
      next unless id.start_with?("v:")
      inputs = @rows.key?(id) ? [id] : sources(id)
      edges = inputs.flat_map { |k| @rows.fetch(k) }
      next unless edges.any? do |e|
        call = @expressions[e]
        e.stop == :receiver && call.name == :find && call.receiver.is_a?(Prism::CallNode)
      end
      c[:find] += 1
      next unless edges.any? { |e| scoped(@expressions[e]) }
      c[:scope] += 1
      values = edges.map { |e| scoped(@expressions[e]) || edge_domain(e, @finite, :ordinary) }
      next if values.include?(nil)
      labels = values.flatten.uniq
      c[:finite] += 1
      next unless labels.size == 2 && labels.include?("::Array")
      next if req[id].subset?(self.class.core.fetch("::Array"))
      c[:gain] += 1
      sources_seen.merge(inputs)
      c[:inherited] += 1 unless @rows.key?(id)
      c[:direct] += 1 unless @scan.demands.fetch(id, Set.new).subset?(self.class.core.fetch("::Array"))
    end
    c[:source_count] += sources_seen.size
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ScopeRanking.new(Input.read(root)).measure(counts) }
  p counts
end
