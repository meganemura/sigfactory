# frozen_string_literal: true

require_relative "paid_formal"
require_relative "view_limits"

module Chain
  class FormalLimits < PaidFormal
    def classify(raw)
      calls = Hash.new { |h,k| h[k] = [] }
      defs.each do |owner, nodes|
        next unless nodes.one?
        ResponseRoute.nodes(nodes.first).grep(Prism::CallNode).each do |call|
          dest = origin(call, owner)
          calls[dest] << call if dest
        end
      end
      groups = {}
      defs.each do |key, nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          next unless raw.rows.fetch(id, []).filter_map(&:stop).uniq == [:parameter_shape]
          groups[id] = case param.type
                       when :rest_parameter_node then :rest
                       when :keyword_rest_parameter_node then :keyword_rest
                       when :block_parameter_node then :block
                       else
                         matches = calls[key].map { |c| Binding.match(params,c) }
                         if matches.empty?
                           :unseen
                         elsif matches.any?(Symbol)
                           :unsupported
                         elsif matches.all? { _1.fetch(param.name).first == :default }
                           :defaults
                         else
                           :supplied
                         end
                       end
        end
      end
      groups
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        [raw, scan.classify(raw), linked, ids, extra, demands, missing]
      end
    end

    def self.data(pairs)
      runs = pairs.map { gather(*_1) }
      PaidLimits.prepare(runs).zip(runs).map do |row, run|
        expected = row.last.select { |_,v| v == :parameter_shape }.keys
        raise "Population mismatch" unless expected.to_set == run[1].keys.to_set
        [*row.take(5), run[1]]
      end
    end

    def self.trials(data)
      sets = { syntax: %i[rest keyword_rest block], matched: %i[defaults supplied],
               callers: %i[defaults supplied unsupported unseen] }
      rows = PaidLimits.trials(data)
      sets.each do |kind, eligible|
        subset = data.map do |row|
          [*row.take(5), row.last.select { |_,v| eligible.include?(v) }.transform_values { :compatible }]
        end
        trial = kind == :syntax ? subset : ViewLimits.paid(subset, per_definition: true, stop: :parameter_shape)
        rows[kind] = PaidLimits.measure(trial, :compatible)
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::FormalLimits.data(pairs)
  p data.flat_map { _1.last.values }.tally
  Chain::PaidLimits.report(data, Chain::FormalLimits.trials(data), pairs.map(&:last))
end
