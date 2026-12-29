# frozen_string_literal: true

require_relative "input_cut"

module Chain
  class OccurrenceCut < ReceiverRoots
    attr_reader :hidden

    def bound_graph
      copy = super
      @events.each do |id, events|
        next if events.empty? || events.any? { !_1[2] }
        copy.rows.fetch(id).zip(events).each do |edge, event|
          @hidden[edge] = event[2] if edge.stop == :unknown_value
        end
      end
      copy
    end

    def self.collect(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        g = InputCut.project(graph, ids, extra, demands)
        options = g.rows.to_h do |id, edges|
          groups = edges.filter_map do |e|
            next unless e.stop
            scan.hidden.fetch(e, {}).select { |k, _| k != id && g.rows.key?(k) }
          end
          [id, groups]
        end
        return yield(g, options, graph, ids, extra, demands, missing) if block_given?
        [g, options]
      end
    end

    def self.relaxation(g, options, roles, free: false)
      copy = Graph.new
      g.rows.each do |id, edges|
        sets = options.fetch(id).map do |group|
          group.filter_map { |key, seen| key if !roles || seen.intersect?(roles) }
        end
        if sets.any?(&:empty?)
          copy.rows[id] = edges
        else
          copy.rows[id] = edges.reject(&:stop)
          sets.flatten.uniq.each do |slot|
            if free
              copy.add(id, :availability, literal: :available)
            else
              copy.add(id, :availability, source: slot)
            end
          end
        end
      end
      copy
    end

    def self.report(runs)
      [[], [:root], [:root, :receiver], [:root, :receiver, :argument], nil].each do |roles|
        rows = runs.map do |g, options|
          model = Minimum.new(relaxation(g, options, roles))
          strict = model.bounds
          optimistic = Minimum.new(relaxation(g, options, roles, free: true)).bounds
          strict.merge(optimistic: optimistic[:lower])
        end
        p roles: roles, counts: %i[structural_base forced cyclic_groups optimistic lower upper following].to_h { |k| [k, rows.sum { _1[k] }] }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::OccurrenceCut.report(ARGV.each_slice(2).map { Chain::OccurrenceCut.collect(*_1) })
end
