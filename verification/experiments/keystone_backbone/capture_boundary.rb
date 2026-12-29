# frozen_string_literal: true

require_relative "local_boundary"

class CaptureBoundary < LocalBoundary
  def initialize(source)
    @capture = {}.compare_by_identity
    @binding_keys = {}.compare_by_identity
    @untouched = {}.compare_by_identity
    super(source) do |key, read, parents, writes|
      @binding_keys[read] = key
      if read.depth.zero?
        @untouched[read] = formal(@trace.defs.fetch(key).first, read)
        next
      end
      @capture[read] = resolve(key, read, parents, writes)
    end
  end

  def formal(owner, read)
    param = owner.parameters&.compact_child_nodes&.find { |n| n.respond_to?(:name) && n.name == read.name }
    param&.type || :other
  end

  def resolve(key, read, parents, writes)
    path = []
    node = read
    while (node = parents[node])
      path << node
    end
    scopes = path.select { |n| Chain::Requirements::SCOPES.any? { |s| n.is_a?(s) } }
    owner = scopes[read.depth]
    return [:outer_block] unless owner.is_a?(Prism::DefNode)
    return [:reflection] if ResponseRoute.nodes(owner).grep(Prism::CallNode).any? { |n| Chain::Requirements::REFLECTION.include?(n.name) }
    param = @trace.parameter_id(key, read.name)
    if writes.empty?
      return [:parameter, param] if @trace.parameters.fetch(key, []).include?(param)
      return [formal(owner, read)]
    end
    return [:multiple] unless writes.one?
    write = writes.first
    return [:complex] unless write.is_a?(Prism::LocalVariableWriteNode) && write.depth.zero?
    list = parents[write]
    return [:conditional] unless list.equal?(owner.body) && list.is_a?(Prism::StatementsNode)
    child = path[path.index(list) - 1]
    return [:conditional] unless list.body.index(write) < list.body.index(child)
    value = write.value
    case value
    when Prism::ArrayNode then [:literal, "::Array"]
    when Prism::HashNode then [:literal, "::Hash"]
    when Prism::IntegerNode then [:literal, "::Integer"]
    when Prism::StringNode then [:literal, "::String"]
    when Prism::CallNode
      dest = @trace.origin(value, key)
      return [:unknown_call] unless dest && !value.safe_navigation? && !value.block && !value.attribute_write?
      return [:constructor, dest.first] if value.name == :new && dest.last == "initialize"
      [:call, @trace.method_id(dest)]
    else [value.type]
    end
  end

  def audit(c)
    req = demands(:all)
    f = models(:none, wide: true)
    chosen = Set.new
    @ids.each do |id|
      next if req[id].empty? || !f[id].include?(:other1) || blockers(id) != [:local_binding]
      reads = origins(id)
      if reads.all? { |r| @untouched.key?(r) }
        types = reads.map { |r| @untouched[r] }.uniq
        c[[:no_store, types.one? ? types.first : :mixed]] += 1
      end
      next unless reads.all? { |r| @capture.key?(r) }
      chosen << id
      kinds = reads.map { |r| @capture[r].first }.uniq
      c[kinds.one? ? kinds.first : :mixed] += 1
    end
    c[:sites] += chosen.size
    [false, true].each do |forward|
      table = forward ? @finite.dup : {}
      loop do
        before = table.size
        @rows.each do |id, edges|
          next if table.key?(id) || (!forward && !chosen.include?(id))
          inputs = edges.map do |e|
            if e.stop == :local_binding && chosen.include?(id)
              kind, key = @capture.fetch(@calls.fetch(e))
              %i[literal constructor].include?(kind) ? [key] : table[key]
            elsif forward
              edge_domain(e, table, :ordinary)
            end
          end
          table[id] = inputs.flatten.uniq unless inputs.include?(nil)
        end
        break if table.size == before
      end
      c[[forward, :one]] += table.values.count(&:one?)
      c[[forward, :bounded]] += chosen.count { |id| table.key?(id) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| CaptureBoundary.new(Input.read(root)).audit(counts) }
  p counts
end
