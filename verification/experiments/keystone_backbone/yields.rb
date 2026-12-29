# frozen_string_literal: true

require_relative "local_paths"

class YieldPaths < LocalPaths
  # Each tuple contains labels after Ruby's single-value decomposition.
  # A missing second element binds nil. A nil tuple is an unknown adapter.
  def self.second(tuples)
    Dispatch.classify(tuples.map { |tuple| tuple&.fetch(1, "nil") })
  end

  def family(call)
    candidates = @owners.fetch(call.name.to_s, [])
    return [:missing, [nil]] if candidates.empty?
    bodies = candidates.flat_map { defs.fetch(_1) }
    return [:no_yield, [nil]] unless bodies.any? { |body| ResponseRoute.nodes(body).any? { _1.is_a?(Prism::YieldNode) } }
    params = call.block.parameters
    args = params.parameters if params.is_a?(Prism::BlockParametersNode)
    return [:binding, [nil]] unless args.is_a?(Prism::ParametersNode) &&
      args.requireds.one? && args.compact_child_nodes == args.requireds &&
      args.requireds.first.is_a?(Prism::RequiredParameterNode)
    values = bodies.flat_map do |body|
      statements = body.body
      next [nil] unless statements.is_a?(Prism::StatementsNode) && !body.parameters
      statements.body.map do |stmt|
        next unless stmt.is_a?(Prism::YieldNode)
        actual = stmt.arguments&.arguments || []
        next unless actual.one?
        value = actual.first
        next LITERALS[value.type] unless value.is_a?(Prism::CallNode)
        next unless value.name == :new && value.receiver.is_a?(Prism::ConstantReadNode) &&
                    !value.safe_navigation? && !value.block
        "::#{value.receiver.name}"
      end
    end
    [values.include?(nil) ? :opaque : :direct, values]
  end

  def origins(id, path = Set.new)
    return super unless @families && @families.key?(id)
    @families.fetch(id)
  end

  def inspect_binding(call, name, counts)
    args = call.block.parameters.parameters
    counts[[:arity, args.requireds.size]] += 1 if args.is_a?(Prism::ParametersNode)
    counts[[:index, args.requireds.index { _1.respond_to?(:name) && _1.name == name }]] += 1
    counts[:plain_pair] += 1 if args.requireds.size == 2 && args.compact_child_nodes == args.requireds && args.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
    counts[:lexical_owners] += @owners.fetch(call.name.to_s).size
    @owners.fetch(call.name.to_s).each do |key|
      counts[:direct_conversion] += 1 if defs.key?([key.first, false, "to_ary"])
      defs.fetch(key).each do |body|
        ResponseRoute.nodes(body).grep(Prism::YieldNode).each do |site|
          actual = site.arguments&.arguments || []
          counts[[:yield_arity, actual.size]] += 1
          counts[[:shape, actual.first.type]] += 1 if actual.one?
        end
      end
    end
  end

  def inspect_inputs(source, counts)
    compare(source, Hash.new(0))
    @owners = defs.keys.reject { _1[1] }.group_by(&:last)
    @owners.values.flatten(1).each do |key|
      defs.fetch(key).each do |body|
        sites = ResponseRoute.nodes(body).grep(Prism::YieldNode)
        next if sites.empty?
        counts[:yield_bodies] += 1
        counts[:yield_sites] += sites.size
        counts[:multi_site] += 1 if sites.size > 1
        counts[:literal_sites] += sites.count { |site| site.arguments&.arguments&.one? && LITERALS.key?(site.arguments.arguments.first.type) }
      end
    end
    @families = {}
    @selected.each do |id|
      next if @changes.include?(id)
      rows = graph.rows.fetch(id)
      calls = rows.filter_map { @block_calls&.[](_1) }
      next if calls.empty?
      counts[:sources] += 1
      tags = calls.flat_map do |call, name|
        status, values = family(call)
        counts[[:binding, status]] += 1
        inspect_binding(call, name, counts) if status == :binding
        values
      end.to_set
      tags << nil unless calls.size == rows.size
      @families[id] = tags
    end
    selected = graph.rows.filter_map do |id, rows|
      matches = rows.select { _1.message && @families.key?(_1.source) }
      counts[:uses] += matches.size
      id unless matches.empty?
    end
    measure_graph(counts, selected)
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| YieldPaths.new.inspect_inputs(Input.read(root), counts) }
  p counts
end
