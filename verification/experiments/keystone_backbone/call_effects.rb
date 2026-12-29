# frozen_string_literal: true

require_relative "receiver_flow"

class CallEffects < ReceiverFlow
  def preserves?(node, state)
    return super unless @stable.is_a?(Hash)
    @stable.fetch(:check).call(node, state, @key, field?(node.receiver))
  end

  def replay(id, &check)
    trace(id, stable: { check: check })
  end

  def critical(id)
    sites = {}.compare_by_identity
    all = replay(id) do |node, state, key, same|
      sites[node] = [state, key, same]
      true
    end
    same = trace(id, stable: :same)
    other = trace(id, stable: :other)
    targets = all.each_index.select { |i| all[i][0].one? && same[i][0].size > 1 && other[i][0].size > 1 }
    return {} if targets.empty?
    result = targets.to_h { |i| [i, {}.compare_by_identity] }
    sites.each do |node, info|
      trial = replay(id) { |call, *| !node.equal?(call) }
      targets.each { |i| result[i][node] = info if trial[i][0] != all[i][0] }
    end
    result
  end

  LEAVES = %i[statements_node instance_variable_read_node local_variable_read_node
              self_node nil_node true_node false_node integer_node string_node
              symbol_node arguments_node return_node].freeze

  def destination(node, state, key, same)
    if same
      [state.first, false, node.name.to_s] if state.one?
    else
      @scan.origin(node, key)
    end
  end

  # Only admit fixed positional methods with a simple expression tree.
  # Missing bodies, cycles, blocks and non-self nested calls stay open.
  def effect(dest, field, stack = [])
    bodies = @scan.defs.fetch(dest, [])
    return :missing if bodies.empty?
    return :ambiguous unless bodies.one?
    return :recursive if stack.include?(dest)
    body = bodies.first
    nodes = ResponseRoute.nodes(body)
    return :write if nodes.any? { |n| n.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/) && n.name == field }
    params = body.parameters
    return :opaque if params && params.compact_child_nodes != params.requireds
    return :leaf unless body.body
    results = ResponseRoute.nodes(body.body).map do |n|
      next :leaf if LEAVES.include?(n.type)
      next :opaque unless n.is_a?(Prism::CallNode) && !n.block &&
                          (!n.receiver || n.receiver.is_a?(Prism::SelfNode))
      effect(@scan.origin(n, dest), field, stack + [dest])
    end
    return :nested_write if results.intersect?([:write, :nested_write])
    results.all?(:leaf) ? :leaf : :opaque
  end

  def measure(counts)
    distinct = {}.compare_by_identity
    destinations = Set.new
    calls.each do |id, reads|
      field = reads.first.last.receiver.name
      classify = lambda do |node, state, key, same|
        effect(destination(node, state, key, same), field)
      end
      checked = replay(id) { |*args| classify.call(*args) == :leaf }
      wide = nil
      checked.each_with_index do |(f, r), i|
        status = if r.empty?
                   :empty
                 elsif f.one?
                   :forward
                 elsif r.one?
                   :extra
                 else
                   :alternative
                 end
        counts[status] += 1
        next unless status == :extra
        wide ||= trace(id, unknown: true, stable: { check: ->(*args) { classify.call(*args) == :leaf } })
        counts[:retained] += 1 if wide[i][1] == r
      end
      targets = critical(id)
      next if targets.empty?
      counts[:fields] += 1
      targets.each do |i, sites|
        counts[:targets] += 1
        counts[:recovered] += 1 if checked[i][0].one?
        counts[:both] += 1 if sites.values.map(&:last).uniq.size == 2
        counts[:missing_target] += 1 if sites.any? { |n, info| classify.call(n, *info) == :missing }
        profile = sites.map do |node, info|
          dest = destination(node, *info)
          next :no_owner unless dest
          @scan.defs.key?(dest) ? :body : :no_definition
        end
        counts[[:profile, *profile.uniq.sort]] += 1
        sites.each do |node, info|
          kind = classify.call(node, *info)
          role = info.last ? :same : :other
          counts[[:uses, role, kind]] += 1
          dest = destination(node, *info)
          detail = if !dest
                     :no_owner
                   elsif kind == :missing
                     :no_definition
                   elsif kind == :opaque
                     body = @scan.defs.fetch(dest).first
                     nodes = ResponseRoute.nodes(body)
                     nodes.any? { |n| n.is_a?(Prism::CallNode) } ? :nested_send : :unsupported
                   else
                     kind
                   end
          distinct[node] = [role, detail]
          destinations << destination(node, *info) unless kind == :missing
        end
      end
    end
    distinct.each_value { |role, kind| counts[[:distinct, role, kind]] += 1 }
    counts[:bodies] += destinations.size
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| CallEffects.new(Input.read(root)).measure(counts) }
  p counts
end
