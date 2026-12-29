# frozen_string_literal: true

require_relative "inherited_fields"

class MemoBoundary < InheritedFields
  def initialize(source)
    super
    @stores = Hash.new { |h, k| h[k] = [] }
    @fields = {}
    @scan.defs.each do |key, bodies|
      next if key[1]
      bodies.each do |body|
        ResponseRoute.nodes(body).each do |node|
          next unless node.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/)
          field = @scan.field(key, node.name)
          @stores[field] << node
          @fields[node.location.start_offset] = field
        end
      end
    end
  end

  def rhs(node)
    case node
    when Prism::ArrayNode then "::Array"
    when Prism::HashNode then "::Hash"
    when Prism::CallNode
      owner = constant(node.receiver)
      owner if node.name == :new && !node.block && !node.safe_navigation? && @base.include?(owner)
    end
  end

  def leaves(id, stop, seen = Set.new)
    return [] unless seen.add?(id)
    @rows.fetch(id, []).flat_map do |e|
      next [[id, e]] if e.stop == stop
      next [] unless e.source
      dest = e.message ? "m:#{@closed.fetch(e.source).type}##{e.message}" : e.source
      leaves(dest, stop, seen)
    end
  end

  def measure(c)
    f = models(:none, wide: true)
    req = demands(:all)
    chosen = {}.compare_by_identity
    eligible = {}.compare_by_identity
    roots = Set.new
    @ids.each do |id|
      next if req[id].empty? || !f[id].include?(:other1)
      causes = blockers(id)
      c[[:mixed, causes.size]] += 1 if causes.size > 1
      case causes
      when [:memoization]
        c[:memo] += 1
        pairs = leaves(id, :memoization)
        nodes = pairs.map { |_, e| @expressions.fetch(e) }
        c[:rhs] += 1 if nodes.all? { |n| rhs(n.value) }
        next unless nodes.all? do |n|
          field = @fields[n.location.start_offset]
          field && @stores[field].one?
        end
        c[:sole] += 1
        pairs.each { |_, e| eligible[e] = true }
        pairs.each do |_, e|
          label = rhs(@expressions.fetch(e).value)
          chosen[e] = [label] if label
        end
      when [:no_visible_write]
        c[:missing] += 1
        ids = leaves(id, :no_visible_write).map(&:first).uniq
        roots.merge(ids)
        next unless ids.all? { |k| !sources(k).empty? }
        c[:parents] += 1
        c[:bounded] += 1 if ids.all? { |k| sources(k).all? { |s| @finite.key?(s) } }
      end
    end
    yield chosen, eligible if block_given?
    c[:roots] += roots.size
    c[:with_parent] += roots.count { |k| !sources(k).empty? }
    [false, true].each do |forward|
      table = forward ? @finite.dup : {}
      loop do
        before = table.size
        @rows.each do |id, edges|
          next if table.key?(id)
          values = edges.map { |e| chosen[e] || (forward ? edge_domain(e, table, :ordinary) : nil) }
          table[id] = values.flatten.uniq unless values.include?(nil)
        end
        break if before == table.size
      end
      c[[forward, :one]] += table.values.count(&:one?)
      c[[forward, :multi]] += (table.keys - @finite.keys).count { |k| table[k].size > 1 }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| MemoBoundary.new(Input.read(root)).measure(counts) }
  p counts
end
