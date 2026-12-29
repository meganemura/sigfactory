# frozen_string_literal: true

require_relative "outcome_limits"

module Chain
  class ConversionExits < OutcomeLimits
    SCALARS = %i[to_i to_int to_f to_s to_str to_sym intern Integer Float String Symbol].freeze
    CONTAINERS = %i[to_a to_ary to_h to_hash Array Hash].freeze

    def self.exits(node)
      parts = ResponseRoute.nodes(node)
      return [] if parts.any? { |p| p != node && %i[def_node class_node module_node singleton_class_node].include?(p.type) }
      values = leaves(node.body)
      parts.grep(Prism::ReturnNode).each do |ret|
        args = ret.arguments&.arguments || []
        values.concat(args.size > 1 ? [ret] : leaves(args.first))
      end
      values
    end

    def self.screen(node)
      values = exits(node)
      calls = values.grep(Prism::CallNode)
      conversions = calls.select { |c| SCALARS.include?(c.name) || CONTAINERS.include?(c.name) }
      return unless conversions.any?
      return :partial unless conversions.size == values.size
      return :complex if conversions.any? { |c| c.block || c.safe_navigation? || c.attribute_write? }
      return :container if conversions.any? { |c| CONTAINERS.include?(c.name) }
      :scalar
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if i == app }.to_set
          model = Minimum.new(row.first)
          known = model.close(paid)
          scan = new
          scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
          targets = row[1].grep_v(/^m:.*#initialize$/).to_set - row[4] - known
          hits = Set.new
          scan.defs.each do |key,nodes|
            id = scan.method_id(key)
            next unless targets.include?(id) && nodes.one?
            kind = screen(nodes.first)
            next unless kind
            counts[kind] += 1
            hits << id
          end
          counts[:downstream] += ((model.close(paid | hits) - hits) & targets).size
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ConversionExits.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
