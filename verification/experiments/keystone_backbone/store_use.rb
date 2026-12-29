# frozen_string_literal: true

require_relative "finder_population"

class StoreUse < FinderPopulation
  def first_send(node, name)
    case node
    when Prism::IfNode, Prism::UnlessNode
      first_send(node.predicate, name)
    when Prism::AndNode, Prism::OrNode
      first_send(node.left, name)
    when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
      first_send(node.value, name)
    when Prism::CallNode
      r = node.receiver
      if r.is_a?(Prism::InstanceVariableReadNode) && r.name == name
        node unless node.safe_navigation?
      else
        first_send(r, name)
      end
    end
  end

  def events
    grouped = Hash.new { |h, k| h[k] = [] }
    @scan.defs.each do |key, bodies|
      next if key[1] || !bodies.one?
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      nexts = {}.compare_by_identity
      nodes.grep(Prism::StatementsNode).each do |list|
        list.body.each_cons(2) { |a, b| nexts[a] = b }
      end
      failures = nodes.grep(Prism::CallNode).select { |n| !n.receiver && %i[raise fail].include?(n.name) }
      nodes.each do |write|
        next unless write.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/)
        name = write.name
        marks = Set.new
        if write.is_a?(Prism::InstanceVariableWriteNode) && write.value.is_a?(Prism::CallNode) &&
           lookup(write.value, false)&.include?("::Array")
          marks << :finder
        end
        failures.each do |n|
          marks << :prior if n.location.end_offset <= write.location.start_offset
          marks << :inside if n.location.start_offset.between?(write.location.start_offset, write.location.end_offset - 1)
          marks << :after if n.location.start_offset >= write.location.end_offset
        end
        sends = nodes.grep(Prism::CallNode).select do |n|
          n.receiver.is_a?(Prism::InstanceVariableReadNode) && n.receiver.name == name && !n.safe_navigation?
        end
        marks << :later if sends.any? { |n| n.location.start_offset >= write.location.end_offset }
        if write.is_a?(Prism::InstanceVariableWriteNode) && (call = first_send(nexts[write], name))
          marks << :adjacent
          if !call.arguments && !call.block
            marks << :simple
            marks << :reject_nil unless self.class.core.fetch("nil").include?(call.name.to_s)
            marks << :reject_array unless self.class.core.fetch("::Array").include?(call.name.to_s)
          end
        end
        grouped[@scan.field(key, name)] << marks
      end
    end
    grouped
  end

  def measure(c)
    table = closure
    groups = events
    @ids.grep(/^v:/).each do |id|
      next if table.fetch(id, []).one?
      c[:open] += 1
      records = groups.fetch(id, [])
      next if records.empty?
      c[:written] += 1
      finite = table.key?(id)
      c[:finite] += 1 if finite
      %i[prior inside after later adjacent simple reject_nil reject_array].each do |mark|
        c[[mark, :some]] += 1 if records.any? { |r| r.include?(mark) }
        next unless records.all? { |r| r.include?(mark) }
        c[[mark, :every]] += 1
        c[[mark, :finite]] += 1 if finite
      end
      next unless finite && table[id].size == 2 && table[id].include?("::Array")
      next if @scan.demands.fetch(id, Set.new).subset?(self.class.core.fetch("::Array"))
      c[:previous] += 1
      ambiguous = records.select { |r| r.include?(:finder) }
      c[:finder_seen] += 1 unless ambiguous.empty?
      %i[later adjacent simple reject_array].each do |mark|
        c[[:ambiguous, mark]] += 1 if !ambiguous.empty? && ambiguous.all? { |r| r.include?(mark) }
      end
      c[:previous_later] += 1 if records.any? { |r| r.include?(:later) }
      c[:previous_every] += 1 if records.all? { |r| r.include?(:reject_array) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| StoreUse.new(Input.read(root)).measure(counts) }
  p counts
end
