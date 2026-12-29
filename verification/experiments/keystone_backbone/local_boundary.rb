# frozen_string_literal: true

require_relative "receiver_boundary"

class LocalBoundary < TracedBoundary
  def initialize(source)
    super(source, stop: :local_binding)
    @info = {}.compare_by_identity
    @trace.defs.each do |key, bodies|
      next unless bodies.one?
      nodes = ResponseRoute.nodes(bodies.first)
      parents = {}.compare_by_identity
      nodes.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
      writes = nodes.select { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.group_by(&:name)
      nodes.grep(Prism::LocalVariableReadNode).each do |read|
        scope = parents[read]
        scope = parents[scope] until !scope || Chain::Requirements::SCOPES.any? { |s| scope.is_a?(s) }
        list = writes.fetch(read.name, [])
        category = if read.depth.positive?
                     :captured
                   elsif scope && scope != bodies.first
                     :nested
                   elsif list.empty?
                     :no_store
                   elsif list.size > 1
                     :multiple
                   elsif list.first.is_a?(Prism::LocalVariableWriteNode)
                     :single
                   else
                     :complex
                   end
        @info[read] = [category, list, scope, parents[scope], read]
        yield key, read, parents, list if block_given? && %i[captured no_store].include?(category)
      end
    end
  end

  def audit(c)
    f = models(:none, wide: true)
    req = demands(:all)
    @ids.each do |id|
      next unless !req[id].empty? && f[id].include?(:other1) && blockers(id) == [:local_binding]
      records = origins(id).map { |read| @info.fetch(read) }
      raise if records.empty?
      c[:sites] += 1
      kinds = records.map(&:first).uniq
      c[kinds.one? ? kinds.first : :mixed] += 1
      if kinds == [:nested]
        blocks = records.map { |r| r[3] }
        names = blocks.map { |n| n.is_a?(Prism::CallNode) ? n.name : :other }.uniq
        c[[:block, names.one? ? names.first : :mixed]] += 1
        c[:array] += 1 if blocks.all? { |n| n.is_a?(Prism::CallNode) && n.receiver.is_a?(Prism::ArrayNode) }
        if names == [:each] || names == [:map]
          roots = blocks.map { |n| n.receiver&.type }.uniq
          c[[:origin, roots.one? ? roots.first : :mixed]] += 1
          c[:stored_array] += 1 if blocks.all? do |call|
            recv = call.receiver
            recv.is_a?(Prism::LocalVariableReadNode) && @trace.substitute?(recv) &&
              @trace.instance_variable_get(:@values).fetch(recv).is_a?(Prism::ArrayNode)
          end
        end
        c[:formal] += 1 if records.all? do |_, _, scope, _, read|
          scope.is_a?(Prism::BlockNode) && scope.parameters.is_a?(Prism::BlockParametersNode) &&
            scope.parameters.parameters&.requireds&.any? { |p| p.is_a?(Prism::RequiredParameterNode) && p.name == read.name }
        end
      end
      c[:simple] += 1 if records.all? { |_, ws, *| !ws.empty? && ws.all? { |w| w.is_a?(Prism::LocalVariableWriteNode) } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| LocalBoundary.new(Input.read(root)).audit(counts) }
  p counts
end
