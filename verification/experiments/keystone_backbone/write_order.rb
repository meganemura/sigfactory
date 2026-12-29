# frozen_string_literal: true

require_relative "site_ranking"

class WriteOrder < SiteRanking
  # Optimistic screen only. Earlier textual writes may be conditional.
  def reads
    groups = Hash.new { |h, id| h[id] = [] }
    @adjacent = Hash.new { |h, id| h[id] = [] }
    @scan.defs.each do |key, bodies|
      next if key[1] || !bodies.one?
      stores = {}.compare_by_identity
      body = bodies.first.body
      if body.is_a?(Prism::StatementsNode)
        body.body.each_cons(2) do |write, read|
          next unless write.is_a?(Prism::InstanceVariableWriteNode)
          read = read.receiver if read.is_a?(Prism::CallNode)
          next unless read.is_a?(Prism::InstanceVariableReadNode) && read.name == write.name
          stores[read] = write.value
        end
      end
      nodes = ResponseRoute.nodes(bodies.first).select { |n| n.class.name.start_with?("Prism::InstanceVariable") }
      nodes.group_by(&:name).each do |name, events|
        writes = events.reject { |n| n.is_a?(Prism::InstanceVariableReadNode) }
        events.each do |node|
          next if node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableTargetNode)
          @adjacent[@scan.field(key, name)] << stores[node]
          groups[@scan.field(key, name)] << writes.any? { |w| w.location.end_offset <= node.location.start_offset }
        end
      end
    end
    groups
  end

  def audit(c)
    groups = reads
    f = models(:none, wide: true)
    both = models(:fields, wide: true)
    only = models(:fields, wide: true, forward: false)
    @ids.each do |id|
      [f, only, both].each_with_index do |table, i|
        c[[i, [table.fetch(id).size, 2].min]] += 1
      end
      next unless both[id].one? && f[id].size > 1
      c[[:gain, id[0]]] += 1
      next unless id.start_with?("v:")
      flags = groups.fetch(id, [])
      c[:prior_adjacent] += 1 if flags.any? && @adjacent[id].all?
      c[flags.empty? ? :unread : flags.all? ? :covered : flags.any? ? :partial : :entry] += 1
    end
    groups.each do |id, flags|
      next unless f.fetch(id).size > 1
      c[:read_fields] += 1
      c[:adjacent] += 1 if @adjacent[id].all?
      @adjacent[id].each { |n| c[n.class.name] += 1 } if @adjacent[id].all?
      c[:any] += 1 if flags.any?
      c[:all] += 1 if flags.all?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| WriteOrder.new(Input.read(root)).audit(counts) }
  p counts
end
