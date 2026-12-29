# frozen_string_literal: true

require_relative "field_paths"

module FieldEffects
  module_function

  # Only keep tests of guards whose taken arm ends the method.
  def interval(body, read, distance)
    statements = body.body.body
    last = statements.fetch(distance + 1)
    middle = statements[1, distance].map do |stmt|
      return unless stmt.is_a?(Prism::IfNode) && !stmt.subsequent &&
                    stmt.statements&.body&.last.is_a?(Prism::ReturnNode)
      stmt.predicate
    end
    parents = {}
    ResponseRoute.nodes(last).each { |n| n.compact_child_nodes.each { parents[_1] = n } }
    child = read
    prefix = []
    while (parent = parents[child])
      return unless [Prism::AssocNode, Prism::KeywordHashNode, Prism::ArgumentsNode, Prism::CallNode].any? { parent.is_a?(_1) }
      prefix.concat(parent.compact_child_nodes.take_while { _1 != child })
      child = parent
    end
    { guard: [statements.first.predicate.right], middle: middle, arguments: prefix }
  end

  def audit_receiver(scanner, call, read, counts)
    keys = scanner.defs.keys.select { |key| !key[1] && key.last == call.name.to_s }
    counts[[:owners, keys.size]] += 1
    keys.flat_map { scanner.defs.fetch(_1) }.each do |body|
      parts = ResponseRoute.nodes(body)
      stores = parts.select { |n| n.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/) }
      counts[:direct_store] += 1 if stores.any? { _1.name == read.name }
      counts[:guard_candidates] += 1
      counts[:guard_opaque] += 1 if parts.grep(Prism::CallNode).any?
    end
  end

  def measure(source, counts, trust: [])
    Paired.inventory(source, counts) do |scanner, owner, read, _side, _closed|
      bodies = scanner.defs.fetch(owner)
      gate = FieldPaths.gate(bodies.first, read) if bodies.one?
      next ShortCircuit::DOMAIN unless gate
      groups = interval(bodies.first, read, gate.last)
      next ShortCircuit::DOMAIN unless groups
      counts[:intervals] += 1
      unresolved = []
      groups.each do |phase, roots|
        nodes = roots.flat_map { ResponseRoute.nodes(_1) }
        counts[[:roots, phase]] += roots.size
        effects = nodes.reject { |n| n.is_a?(Prism::SymbolNode) || n.is_a?(Prism::InstanceVariableReadNode) }
        unresolved << phase unless effects.empty? || trust.include?(phase)
        counts[[phase, :constant]] += nodes.grep(Prism::ConstantReadNode).size
        nodes.grep(Prism::CallNode).each do |call|
          target = scanner.origin(call, owner)
          kind = if scanner.defs.key?(target)
                   :visible
                 elsif call.receiver.is_a?(Prism::InstanceVariableReadNode) && call.receiver.name == read.name
                   :on_field
                 elsif target
                   :missing
                 else
                   :unknown
                 end
          counts[[phase, kind]] += 1
          audit_receiver(scanner, call, read, counts) if phase == :guard && kind == :on_field
        end
      end
      next ShortCircuit::DOMAIN unless unresolved.empty?
      counts[:retained] += 1
      ShortCircuit::DOMAIN - ShortCircuit::FALSEY
    end
  end

  # Each guard outcome carries its post-state. A true outcome exits.
  def results(guard, later)
    live = guard.filter_map { |stop, state| state unless stop }
    exact = later.filter_map { |before, after| after if live.include?(before) }.uniq
    marginal = guard.map(&:last)
    local = later.filter_map { |before, after| after if marginal.include?(before) }.uniq
    Dispatch.classify(exact, known_receiver: local.size == 1)
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  sources = ARGV.map { Input.read(_1) }
  [[], [:arguments], %i[arguments guard], %i[arguments guard middle]].each do |trust|
    counts = Hash.new(0)
    sources.each { |source| FieldEffects.measure(source, counts, trust: trust) }
    p trust.empty? ? counts : [trust, counts[:retained], counts[[:nil_result, false]], counts[[:base, :alternative]]]
  end
end
