# frozen_string_literal: true

require_relative "formal_limits"

module Chain
  class IndirectFormals < FormalLimits
    def classify(raw)
      groups = super
      sites = Hash.new { |h,k| h[k] = [] }
      defs.values.flatten.each do |body|
        ResponseRoute.nodes(body).grep(Prism::CallNode).each { |call| sites[call.name.to_s] << call }
      end
      defs.each do |key, nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        candidates = sites[key.last == "initialize" && !key[1] ? "new" : key.last]
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          next unless groups[id] == :unseen
          matches = candidates.map { Binding.match(params,_1) }.grep(Hash)
          groups[id] = if candidates.empty?
                         :absent
                       elsif matches.empty?
                         :incompatible
                       elsif matches.all? { _1.fetch(param.name).first == :default }
                         :only_default
                       else
                         :possible_actual
                       end
        end
      end
      groups
    end

    def self.indirect(pairs)
      data(pairs).map do |row|
        [*row.take(5), row.last.select { |_,v| %i[absent incompatible only_default possible_actual].include?(v) }]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::IndirectFormals.indirect(pairs)
  p data.flat_map { _1.last.values }.tally
  rows = Chain::PaidLimits.trials(data)
  { reviewed: %i[only_default possible_actual], actual: [:possible_actual], absent_paid: [:absent] }.each do |kind, groups|
    active = data.map do |row|
      [*row.take(5), row.last.select { |_,v| groups.include?(v) }.transform_values { :compatible }]
    end
    gated = Chain::ViewLimits.paid(active, per_definition: true, stop: :parameter_shape)
    rows[kind] = Chain::PaidLimits.measure(gated, nil)
  end
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
