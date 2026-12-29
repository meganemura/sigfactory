# frozen_string_literal: true

require_relative "receiver_boundary"

class BlockResults < TracedBoundary
  LABELS = { map: "::Array", sort_by: "::Array", group_by: "::Hash", index_by: "::Hash" }.freeze

  def initialize(source)
    super(source, stop: :complex_call)
  end

  def result(node, symbolic) = BlockResults.result(node, symbolic)

  def self.result(node, symbolic)
    return if node.safe_navigation? || !LABELS.key?(node.name)
    case node.block
    when Prism::BlockNode
      return if ResponseRoute.nodes(node.block).any? { |n| n.is_a?(Prism::BreakNode) }
    when Prism::BlockArgumentNode
      return unless symbolic && node.block.expression.is_a?(Prism::SymbolNode)
    else
      return
    end
    [LABELS.fetch(node.name)]
  end

  def audit(c)
    f = models(:none, wide: true)
    req = demands(:all)
    sites = @ids.select { |id| !req[id].empty? && f[id].include?(:other1) && blockers(id) == [:complex_call] }
    @calls.values.uniq.each do |call|
      next unless result(call, true)
      c[[:calls, call.name]] += 1
      c[:local_name] += 1 if @owners.key?(call.name.to_s)
    end
    sites.each do |id|
      calls = origins(id)
      kinds = calls.map do |n|
        if n.safe_navigation?
          :safe
        elsif n.attribute_write?
          :setter
        else
          n.block.type
        end
      end.uniq
      c[kinds.one? ? kinds.first : :mixed] += 1
      c[:sites] += 1
      c[:covered] += 1 if calls.all? { |n| result(n, true) }
    end
    %i[alone inline both].each do |mode|
      table = mode == :alone ? {} : @finite.dup
      loop do
        before = table.size
        @rows.each do |id, edges|
          next if table.key?(id)
          values = edges.map do |e|
            if @calls.key?(e)
              result(@calls[e], mode != :inline)
            elsif mode != :alone
              edge_domain(e, table, :ordinary)
            end
          end
          table[id] = values.flatten.uniq unless values.include?(nil)
        end
        break if before == table.size
      end
      c[[mode, :fixed]] += table.values.count(&:one?)
      table.each do |id, labels|
        next if @finite.key?(id)
        c[[mode, :target]] += 1 if sites.include?(id)
        c[[mode, :multiple]] += 1 if labels.size > 1
        next if req[id].empty?
        kept = labels.reject do |label|
          %w[::Array ::Hash nil].include?(label) && !req[id].subset?(self.class.core.fetch(label))
        end
        c[[mode, :empty]] += 1 if kept.empty?
        c[[mode, :gain]] += 1 if kept.one? && labels.size > 1
        yield id, labels, req[id] if block_given? && mode == :both && kept.size != labels.size
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| BlockResults.new(Input.read(root)).audit(counts) }
  p counts
end
