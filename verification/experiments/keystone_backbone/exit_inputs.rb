# frozen_string_literal: true

require_relative "continuations"

class ExitInputs < Continuations
  # Query one expression against the frozen closure. Probes have no dependents.
  def tails(node)
    case node
    when nil, Prism::StatementsNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::ReturnNode
      super
    else
      probe = "probe:#{node.location.start_offset}:#{node.location.end_offset}"
      edge(probe, :return, @key, node)
      label = graph.answer(probe, @closed)&.type
      reason = graph.rows.fetch(probe).first.stop || :dependency
      if !label && reason == :dependency
        row = graph.rows.fetch(probe).first
        @counts[[:input, row.message ? :message : row.source&.slice(0)]] += 1
      end
      @counts[[@side, label ? :known : reason]] += 1
      @counts[[@side, :resolved_nonliteral]] += 1 if label && !LITERALS.key?(node.type)
      @counts[[@side, :block_call]] += 1 if node.is_a?(Prism::CallNode) && node.block
      [label]
    end
  end

  def challenge(labels, fixed, counts)
    # Vary callback summaries independently of the choice of exit.
    domain = (labels + %w[nil ::String ::Integer ::Other true false]).uniq
    models = domain.product(labels.each_index.to_a, domain).select do |_, index, result|
      result == labels.fetch(index)
    end
    raise if models.empty?
    raise unless models.all? { |_, _, result| abstract(result) == fixed }
    counts[:survived_domain] += 1
    counts[:models] += models.size
    counts[:uncovered_exit] += 1 if Dispatch.classify(labels.map { abstract(_1) } + [nil]) == [:alternative]
    # Test whether forward agreement could decide it if given every exit.
    joined = Chain::Graph.new
    labels.each { |label| joined.add("result", :return, literal: label) }
    counts[:joined] += 1 if joined.close["result"]&.type == fixed
  end

  def abstract(label)
    %w[true false].include?(label) ? "bool" : label
  end

  def measure(source, counts)

    tree = Prism.parse(source).value
    scan(tree)
    original = build.close
    stronger = Chain::Exits.new.initialize_mode(%i[branch short_circuit receiver])
    stronger.scan(tree)
    stronger.build
    @closed = stronger.exits.close
    @counts = counts
    defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      next unless nodes.grep(Prism::BlockNode).any? { |b| ResponseRoute.nodes(b).any? { _1.is_a?(Prism::ReturnNode) } }
      @key = key
      @rebound = nodes.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
      @side = :explicit
      explicit = nodes.grep(Prism::ReturnNode).flat_map do |jump|
        args = jump.arguments&.arguments || []
        args.size > 1 ? [nil] : tails(args.first)
      end
      @side = :tail
      implicit = tails(body.body)
      counts[[:coverage, !explicit.include?(nil), !implicit.include?(nil)]] += 1
      labels = explicit + implicit
      if nodes.any? { |n| n != body && %i[def_node class_node module_node singleton_class_node lambda_node ensure_node retry_node].include?(n.type) }
        labels << nil
        counts[:unsupported] += 1
      end
      counts[:conflicting_known] += 1 if labels.compact.uniq.size > 1
      counts[:boolean_pair] += 1 if labels.compact.uniq.sort == %w[false true]
      counts[:nil_and_value] += 1 if labels.compact.include?("nil") && labels.compact.uniq.size > 1
      counts[:exit_sites] += explicit.size
      counts[:known_exits] += explicit.compact.size
      boolean = labels.map { abstract(_1) }
      forward = original.key?(method_id(key)) || @closed.key?(method_id(key))
      fixed = Dispatch.classify(boolean, known_receiver: forward)
      counts[[:type, fixed.first]] += 1
      if fixed.first == :extra
        counts[[:witnesses, explicit.size, implicit.size]] += 1
        counts[[:blocks, nodes.grep(Prism::BlockNode).size]] += 1
        counts[[:returns, nodes.grep(Prism::ReturnNode).size]] += 1
        counts[:all_literal] += 1 if nodes.grep(Prism::ReturnNode).all? { |r| r.arguments&.arguments&.one? && %i[true_node false_node].include?(r.arguments.arguments.first.type) }
        counts[:tail_literal] += 1 if body.body.is_a?(Prism::StatementsNode) && %i[true_node false_node].include?(body.body.body.last.type)
        counts[[:reason, stronger.classification[method_id(key)]]] += 1
        challenge(labels, fixed.last, counts)
      end
      result = Dispatch.classify(labels, known_receiver: forward)
      counts[[:result, result.first]] += 1
      counts[[:wide, Dispatch.classify(labels + [nil]).first]] += 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ExitInputs.new.measure(Input.read(root), counts) }
  p counts
end
