# frozen_string_literal: true

require_relative "tail_truth"

class GuardReuse < TailTruth
  def same?(a, b)
    b.class == a.class && b.name == a.name
  end

  def stable?(a, b, nodes)
    local = a.is_a?(Prism::LocalVariableReadNode)
    return false if local && !(a.depth.zero? && b.depth.zero?)
    nodes.none? do |n|
      next false unless n.location.start_offset >= a.location.end_offset &&
                        n.location.start_offset < b.location.start_offset
      (n.class.name.match?(/Variable.*(?:Write|Target)Node/) && n.name == a.name) ||
        (!local && n.is_a?(Prism::CallNode))
    end
  end

  def measure(c)
    f = models(:none, wide: true)
    full = @base | self.class.core.keys | %i[other1 other2]
    alone = @ids.to_h { |id| [id, full] }
    both = f.dup
    audit(Hash.new(0)) do |id, tail, reads, rest, edges|
      pairs = reads.product(rest).select { |a, b| same?(a, b) }
      next if pairs.empty?
      c[:reuse] += 1
      nodes = ResponseRoute.nodes(tail)
      stable = pairs.select { |a, b| stable?(a, b, nodes) }
      c[:screen] += 1 unless stable.empty?
      c[:local] += 1 if stable.any? { |a, _| a.is_a?(Prism::LocalVariableReadNode) }
      negative = tail.is_a?(Prism::UnlessNode)
      alt = negative ? tail.else_clause : tail.subsequent
      arms = [tail.statements, alt.is_a?(Prism::ElseNode) ? alt.statements : nil]
      c[:direct] += 1 if pairs.any? { |_, b| arms.any? { |s| s&.body&.last.equal?(b) } }
      next unless edges.size == 2
      pred = tail.predicate
      if pred.is_a?(Prism::CallNode) && pred.name == :is_a? && !negative &&
         arms.first&.body&.one? && stable.include?([pred.receiver, arms.first.body.first]) &&
         pred.arguments&.arguments&.map(&:slice) == ["String"] && edges.last.literal == "::String"
        c[:string_family] += 1
      end
      nil_test = pred.is_a?(Prism::CallNode) && pred.name == :nil? &&
                 !pred.arguments && !pred.block && !pred.safe_navigation?
      read = nil_test ? pred.receiver : pred
      next unless reads.include?(read)
      masks = arms.each_with_index.map do |s, i|
        next full unless s && s.body.one? && same?(read, s.body.first)
        next full unless stable.include?([read, s.body.first])
        truth = (i == 0) != negative
        test = nil_test ? ["nil"] : full - %w[nil false]
        truth ? test : full - test
      end
      next if masks.all? { |m| m == full }
      c[:projected] += 1
      [{}, f].each_with_index do |table, i|
        union = edges.zip(masks).flat_map { |e, mask| (edge_domain(e, table, :ordinary) || full) & mask }.uniq
        (i.zero? ? alone : both)[id] = union
      end
      c[:narrow] += 1 if both[id].size < f[id].size
    end
    @ids.each do |id|
      [f, alone, both].each_with_index { |t, i| c[[i, [2, t.fetch(id).size].min]] += 1 }
      c[:gain] += 1 if both[id].one? && f[id].size > 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| GuardReuse.new(Input.read(root)).measure(counts) }
  p counts
end
