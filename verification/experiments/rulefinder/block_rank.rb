# frozen_string_literal: true

require_relative "residual"

class BlockRank < Residual
  attr_reader :tails

  def initialize
    super
    @tails = Hash.new { |h, k| h[k] = Set.new }
  end

  def classify_block(outer)
    block = outer.block
    return [:indirect, nil] unless block.is_a?(Prism::BlockNode)
    body = block.body
    return [:complex, nil] unless body.is_a?(Prism::StatementsNode)
    return [:transfer, nil] if body.breadth_first_search do |n|
      %i[return_node break_node next_node redo_node retry_node].include?(n.type)
    end
    inner = body.body.last
    return [:noncall, nil] unless inner.is_a?(Prism::CallNode) && !inner.attribute_write?
    kind = case outer.name
    when :each, :each_with_index, :each_with_object, :tap, :times then :ignored
    when :map, :collect, :filter_map, :flat_map, :then, :yield_self, :reduce, :inject then :value
    when :select, :reject, :filter, :find, :any?, :all?, :none?, :one? then :predicate
    else :unknown
    end
    [kind, [inner.name, outer.name]]
  end

  def flow(n, id)
    super
    outer = resolve(n)
    return unless outer.is_a?(Prism::CallNode) && outer.block && !outer.attribute_write?
    @tails[id] << classify_block(outer)
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  ranks = Hash.new { |h, k| h[k] = [0, 0] }
  rank_slots(ARGV, graph_class: BlockRank) do |g, pool, unknown|
    rest = g.partition(pool).fetch(:residual)
    pool.each do |id|
      if unknown && rest.include?(id) && id.first == :r && g.form(id) == :block_call
        totals[g.classify_block(g.single.fetch(id).first).first] += 1
      end
      g.tails.fetch(id, []).each do |kind, pair|
        next unless pair
        ranks[[kind, pair]][unknown ? 0 : 1] += 1
      end
    end
  end
  p totals
  p ranks.group_by { |(kind, _), _| kind }.transform_values { |rows|
    [rows.size, rows.map { |_, counts| counts.sum }.max, rows.map { |_, counts| counts.first }.max]
  }
  p ranks.select { |_, counts| counts.sum >= 10 }
end
