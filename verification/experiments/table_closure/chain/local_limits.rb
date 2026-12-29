# frozen_string_literal: true

require_relative "paid_formal"
require_relative "view_limits"

module Chain
  class LocalLimits < PaidFormal
    def build
      @origins = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::LocalVariableReadNode)
        graph.rows.fetch(target).drop(first).each do |edge|
          @origins[edge] ||= [expr,key] if edge.stop == :local_binding
        end
      end
      result
    end

    def reason(edge)
      expr, key = @origins[edge]
      return :unmapped unless expr && defs.fetch(key).one?
      return :captured unless expr.depth.zero?
      node = defs.fetch(key).first
      parts = ResponseRoute.nodes(node)
      writes = parts.select { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && n.name == expr.name }
      return :multiple_writes if writes.size > 1
      return :implicit if writes.empty?
      write = writes.first
      return :compound unless write.is_a?(Prism::LocalVariableWriteNode)
      return :send_value if write.value.is_a?(Prism::CallNode)
      :other_value
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        groups = {}
        raw.rows.each do |id, edges|
          stops = edges.select(&:stop)
          next unless stops.map(&:stop).uniq == [:local_binding]
          kinds = stops.map { scan.reason(_1) }.uniq
          groups[id] = kinds.one? ? kinds.first : :mixed
        end
        [raw, groups, linked, ids, extra, demands, missing]
      end
    end

    def self.trials(pairs)
      runs = pairs.map { gather(*_1) }
      data = PaidLimits.prepare(runs)
      local = data.zip(runs).map { |row,run| [*row.take(5),run[1]] }
      p local.flat_map { _1.last.values }.tally
      rows = PaidLimits.trials(local)
      %i[external_call local_binding].each do |kind|
        active = data.map do |row|
          [*row.take(5), row.last.select { |_,v| v == kind }.transform_values { :compatible }]
        end
        gated = ViewLimits.paid(active, stop: kind, per_definition: true)
        rows[kind] = PaidLimits.measure(gated,nil)
      end
      [data, rows]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data, rows = Chain::LocalLimits.trials(pairs)
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
