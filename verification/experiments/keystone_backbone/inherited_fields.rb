# frozen_string_literal: true

require_relative "finder_population"

class InheritedFields < FinderPopulation
  def initialize(source)
    super
    trace = SharedOrigins::Trace.new.initialize_mode(%i[branch short_circuit receiver])
    trace.scan(Prism.parse(source).value)
    rows = trace.build.rows
    raise unless rows == @rows
    @expressions = {}.compare_by_identity
    rows.each do |id, edges|
      edges.each_with_index { |e, i| @expressions[@rows[id][i]] = trace.origins[e] }
    end
    @parents = Hash.new { |h, k| h[k] = Set.new }
    declarations(Prism.parse(source).value, nil)
  end

  def constant(n)
    return unless n.is_a?(Prism::ConstantReadNode) || n.is_a?(Prism::ConstantPathNode)
    "::#{n.slice.delete_prefix("::")}"
  end

  def declarations(node, owner)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      name = node.constant_path.slice
      owner = name.start_with?("::") ? name : "#{owner}::#{name}"
      parent = constant(node.superclass) if node.is_a?(Prism::ClassNode)
      @parents[owner] << parent if parent
      declarations(node.body, owner) if node.body
    when Prism::DefNode, Prism::SingletonClassNode
      return
    when Prism::CallNode
      return unless owner && !node.receiver && %i[include prepend].include?(node.name)
      node.arguments&.arguments&.each do |arg|
        name = constant(arg)
        @parents[owner] << name if name
      end
    else
      node.compact_child_nodes.each { |child| declarations(child, owner) }
    end
  end

  def sources(id)
    owner, name = id.delete_prefix("v:").split("@", 2)
    queue = [owner]
    queue.each { |k| @parents[k].each { |p| queue << p unless queue.include?(p) } }
    queue.drop(1).filter_map do |k|
      dest = "v:#{k}@#{name}"
      dest if @rows.fetch(dest, []).any? { |e| e.stop != :no_visible_write }
    end
  end

  def audit(c)
    f = models(:none, wide: true)
    finder = closure
    req = demands(:all)
    @ids.grep(/^v:/).each do |id|
      next unless f[id].include?(:other1)
      inputs = @rows.key?(id) ? [id] : sources(id)
      next unless inputs.any? do |k|
        @rows.fetch(k).any? do |e|
          call = @expressions[e]
          e.stop == :receiver && call.name == :find && call.receiver.is_a?(Prism::CallNode)
        end
      end
      c[:population_find] += 1
      c[:population_demand] += 1 unless req[id].empty?
    end
    @ids.each do |id|
      next if req[id].empty? || !f[id].include?(:other1) || blockers(id) != [:absent]
      c[:sites] += 1
      next unless id.start_with?("v:") && !@rows.key?(id)
      c[:missing_field] += 1
      next if sources(id).empty?
      inputs = sources(id)
      c[inputs.one? ? :one_source : :several] += 1
      reasons = inputs.flat_map { |k| blockers(k) }.uniq
      c[[:cause, reasons.one? ? reasons.first : :mixed]] += 1
      [@finite, finder].each_with_index do |table, i|
        next unless inputs.all? { |k| table.key?(k) }
        labels = inputs.flat_map { |k| table.fetch(k) }.uniq
        c[[i, labels.one? ? :fixed : :multi]] += 1
      end
      c[:scoped_find] += 1 if inputs.all? do |k|
        @rows.fetch(k).all? { |e| e.stop == :receiver && @expressions.fetch(e).name == :find }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| InheritedFields.new(Input.read(root)).audit(counts) }
  p counts
end
