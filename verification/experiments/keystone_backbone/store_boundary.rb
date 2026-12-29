# frozen_string_literal: true

require_relative "memo_boundary"

class StoreBoundary < MemoBoundary
  def initialize(source)
    super
    @pairs = {}
    @scan.defs.each do |key, bodies|
      next if key[1] || !bodies.one?
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      changed = nodes.filter_map { |n| n.name if n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }
      nodes.grep(Prism::MultiWriteNode).each do |write|
        next if write.rest || !write.rights.empty? || !write.value.is_a?(Prism::ArrayNode)
        values = write.value.elements
        next if values.size != write.lefts.size || values.any? { |v| v.is_a?(Prism::SplatNode) }
        write.lefts.zip(values).each do |target, value|
          next unless target.is_a?(Prism::InstanceVariableTargetNode)
          next unless value.is_a?(Prism::LocalVariableReadNode) && value.depth.zero? && !changed.include?(value.name)
          formal = body.parameters&.compact_child_nodes&.find { |p| p.respond_to?(:name) && p.name == value.name }
          next unless formal
          @pairs[target.location.start_offset] = [@scan.parameter_id(key, value.name), formal.type, key.last]
        end
      end
    end
  end

  def audit(c)
    f = models(:none, wide: true)
    req = demands(:all)
    @ids.each do |id|
      next if req[id].empty? || !f[id].include?(:other1) || blockers(id) != [:complex_store]
      roots = leaves(id, :complex_store).map(&:first).uniq
      stores = roots.flat_map { |k| @stores[k] }.reject { |s| s.is_a?(Prism::InstanceVariableWriteNode) }
      raise if stores.empty?
      kinds = stores.map(&:type).uniq
      c[kinds.one? ? kinds.first : :mixed] += 1
      c[:sites] += 1
      pairs = stores.map { |s| @pairs[s.location.start_offset] }
      next if pairs.include?(nil)
      c[:paired] += 1
      c[:initializer] += 1 if pairs.all? { |_, _, name| name == "initialize" }
      c[:keyword] += 1 if pairs.all? { |_, type, _| type == :required_keyword_parameter_node }
      c[:bounded] += 1 if pairs.all? { |param, _, _| @finite.key?(param) }
      c[:open] += 1 if pairs.any? { |param, _, _| f.fetch(param, []).include?(:other1) }
    end
    @stores.each_value do |stores|
      pairs = stores.map { |s| @pairs[s.location.start_offset] }
      next if pairs.empty? || pairs.include?(nil)
      c[:population] += 1
      c[:population_bounded] += 1 if pairs.all? { |param, _, _| @finite.key?(param) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| StoreBoundary.new(Input.read(root)).audit(counts) }
  p counts
end
