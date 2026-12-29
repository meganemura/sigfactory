# frozen_string_literal: true

require_relative "demand_paths"

class CallerBoundary < DemandPaths
  def initialize(source)
    super
    @calls = ResponseRoute.nodes(Prism.parse(source).value).grep(Prism::CallNode).group_by { |n| n.name.to_s }
    @context = {}
    @scan.defs.each do |key, bodies|
      next unless bodies.one?
      nodes = ResponseRoute.nodes(bodies.first)
      writes = nodes.filter_map { |n| n.name if n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }
      nodes.grep(Prism::CallNode).each do |call|
        call.arguments&.arguments&.each { |a| @context[a.location.start_offset] = [key, writes] }
      end
    end
    @params = {}
    @scan.parameters.each do |key, ids|
      ids.each_with_index { |id, i| @params[id] = [key, i, ids.size] }
    end
  end

  def arguments(id)
    key, i, size = @params.fetch(id)
    name = key.last
    calls = @calls.fetch(name, [])
    calls += @calls.fetch("new", []) if name == "initialize"
    calls.filter_map do |call|
      args = call.arguments&.arguments || []
      next if args.size != size || args.any? { |a| a.is_a?(Prism::SplatNode) || a.is_a?(Prism::KeywordHashNode) }
      args[i]
    end
  end

  def label(arg)
    case arg
    when Prism::IntegerNode then "::Integer"
    when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
    when Prism::ArrayNode then "::Array"
    when Prism::HashNode then "::Hash"
    when Prism::SymbolNode then "::Symbol"
    when Prism::NilNode then "nil"
    when Prism::TrueNode then "true"
    when Prism::FalseNode then "false"
    end
  end

  def bounds(arg)
    literal = label(arg)
    return [literal] if literal
    key, writes = @context[arg.location.start_offset]
    return unless key
    id = case arg
         when Prism::InstanceVariableReadNode
           @scan.field(key, arg.name) unless key[1]
         when Prism::LocalVariableReadNode
           @scan.parameter_id(key, arg.name) if arg.depth.zero? && !writes.include?(arg.name)
         when Prism::CallNode
           dest = @scan.origin(arg, key)
           @scan.method_id(dest) if dest && arg.name != :new && !arg.safe_navigation? && !arg.block && !arg.attribute_write?
         end
    @finite[id]
  end

  def missing(id, seen = Set.new)
    return [] unless seen.add?(id)
    @rows.fetch(id, []).flat_map do |e|
      next [id] if e.stop == :no_visible_call
      next [] unless e.source
      dest = e.message ? "m:#{@closed.fetch(e.source).type}##{e.message}" : e.source
      missing(dest, seen)
    end.uniq
  end

  def measure(c)
    f = models(:none, wide: true)
    req = demands(:all)
    sites = @ids.select { |id| !req[id].empty? && f[id].include?(:other1) && blockers(id) == [:no_visible_call] }
    roots = sites.to_h { |id| [id, missing(id)] }
    args = roots.values.flatten.uniq.to_h { |id| [id, arguments(id)] }
    table = @finite.dup
    args.each do |id, list|
      c[:roots] += 1
      next if list.empty?
      c[:match] += 1
      labels = list.map { |a| label(a) }
      c[:some_literal] += 1 if labels.any?
      c[:all_literal] += 1 unless labels.include?(nil)
      labels = list.map { |a| bounds(a) }
      c[:some_bound] += 1 if labels.any?
      next if labels.include?(nil)
      c[:all_bound] += 1
      table[id] = labels.flatten.uniq
    end
    loop do
      before = table.size
      @rows.each do |id, edges|
        next if table.key?(id)
        inputs = edges.map { |e| edge_domain(e, table, :ordinary) }
        table[id] = inputs.flatten.uniq unless inputs.include?(nil)
      end
      break if table.size == before
    end
    @ids.each do |id|
      c[:forward] += 1 if f[id].one?
      c[:combined] += 1 if table.fetch(id, f[id]).one?
    end
    roots.each do |id, ids|
      raise if ids.empty?
      c[:sites] += 1
      c[:direct] += 1 if ids.include?(id)
      c[:matched] += 1 if ids.all? { |x| !args[x].empty? }
      c[:possible_literal] += 1 if ids.all? { |x| args[x].any? { |a| label(a) } }
      c[:possible_bound] += 1 if ids.all? { |x| args[x].any? { |a| bounds(a) } }
      next unless table.key?(id)
      c[table[id].one? ? :singleton : :finite] += 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| CallerBoundary.new(Input.read(root)).measure(counts) }
  p counts
end
