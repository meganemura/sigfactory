# frozen_string_literal: true

require_relative "demand_paths"
require_relative "shared_origins"

class TracedBoundary < DemandPaths
  def initialize(source, stop: :receiver)
    @stop = stop
    super(source)
    trace = SharedOrigins::Trace.new.initialize_mode(%i[branch short_circuit receiver])
    trace.scan(Prism.parse(source).value)
    @trace = trace
    rows = trace.build.rows
    raise unless rows == @rows
    @calls = {}.compare_by_identity
    rows.each do |id, edges|
      edges.each_with_index do |e, i|
        @calls[@rows[id][i]] = trace.origins.fetch(e) if e.stop == @stop
      end
    end
  end

  def origins(id, seen = Set.new)
    return [] unless seen.add?(id)
    @rows.fetch(id, []).flat_map do |e|
      next [@calls.fetch(e)] if e.stop == @stop
      next [] unless e.source
      dest = e.message ? "m:#{@closed.fetch(e.source).type}##{e.message}" : e.source
      origins(dest, seen)
    end
  end

end

class ReceiverBoundary < TracedBoundary
  def chain(call)
    names = []
    while call.is_a?(Prism::CallNode)
      names.unshift(call.name)
      call = call.receiver
    end
    root = case call
           when Prism::ConstantReadNode, Prism::ConstantPathNode then :constant
           when nil then :implicit
           else call.type
           end
    [root, names]
  end

  def audit(c)
    f = models(:none, wide: true)
    req = demands(:all)
    table = @finite.dup
    loop do
      before = table.size
      @rows.each do |id, edges|
        next if table.key?(id)
        inputs = edges.map do |e|
          next edge_domain(e, table, :ordinary) unless @calls.key?(e)
          owners = @owners.fetch(@calls.fetch(e).name.to_s, [])
          next if owners.empty?
          values = owners.map { |key| table[@scan.method_id(key)] }
          values.flatten.uniq unless values.include?(nil)
        end
        table[id] = inputs.flatten.uniq unless inputs.include?(nil)
      end
      break if table.size == before
    end
    @ids.each do |id|
      c[:forward] += 1 if f[id].one?
      c[:combined] += 1 if table.fetch(id, f[id]).one?
      c[:recovered] += 1 if table.key?(id) && !@finite.key?(id)
      next unless !req[id].empty? && f[id].include?(:other1) && blockers(id) == [:receiver]
      calls = origins(id)
      raise if calls.empty?
      c[:sites] += 1
      c[:finite_in_group] += 1 if table.key?(id)
      c[:one_possible] += 1 if calls.all? { |call| @owners.fetch(call.name.to_s, []).any? { |k| @finite.key?(@scan.method_id(k)) } }
      c[:params] += 1 if calls.all? { |call| chain(call).first == :implicit && chain(call).last.first == :params }
      roots = calls.map { |call| chain(call).first }.uniq
      c[roots.one? ? roots.first : :mixed] += 1
      c[:nested] += 1 if calls.all? { |call| call.receiver.is_a?(Prism::CallNode) }
      c[:visible] += 1 if calls.all? { |call| @owners.key?(call.name.to_s) }
      c[:bounded] += 1 if calls.all? do |call|
        owners = @owners.fetch(call.name.to_s, [])
        !owners.empty? && owners.all? { |key| @finite.key?(@scan.method_id(key)) }
      end
      calls.map(&:name).uniq.each { |name| c[[:last, name]] += 1 }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ReceiverBoundary.new(Input.read(root)).audit(counts) }
  p counts.reject { |k, _| k.is_a?(Array) }
  p counts.select { |k, _| k.is_a?(Array) }.sort_by { |_, v| -v }.take(12)
end
