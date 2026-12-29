# frozen_string_literal: true

require_relative "arguments"
require_relative "../table_closure/chain/exits"

class Continuations < Arguments
  # nil denotes a free label and "nil" the Ruby value.
  def tails(node)
    case node
    when nil then ["nil"]
    when Prism::StatementsNode then tails(node.body.last)
    when Prism::IfNode then tails(node.statements) + tails(node.subsequent)
    when Prism::UnlessNode then tails(node.statements) + tails(node.else_clause)
    when Prism::ElseNode then tails(node.statements)
    when Prism::ReturnNode then [] # collected separately, even in discarded statements
    else [LITERALS[node.type]]
    end
  end

  def exits(body, nodes)
    return [nil] if nodes.any? { |n| n != body && %i[def_node class_node module_node singleton_class_node
      lambda_node ensure_node retry_node].include?(n.type) }
    explicit = nodes.grep(Prism::ReturnNode).flat_map do |jump|
      args = jump.arguments&.arguments || []
      args.size > 1 ? [nil] : tails(args.first)
    end
    tails(body.body) + explicit
  end

  def measure(source, counts)
    tree = Prism.parse(source).value
    scan(tree)
    richer = Chain::Exits.new.initialize_mode(%i[branch short_circuit receiver])
    richer.scan(tree)
    richer.build
    expanded = richer.exits.close
    closed = build.close
    defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      blocks = nodes.grep(Prism::BlockNode)
      yields = nodes.grep(Prism::YieldNode)
      callbacks = blocks + yields
      id = method_id(key)
      labels = exits(body, nodes)
      baseline = closed[id]&.type
      # Retain ordinary forward answers outside the literal fragment.
      labels = [baseline] if baseline
      result = Dispatch.classify(labels, known_receiver: !!baseline)
      cohort = callbacks.empty? ? :control : :callback
      counts[[cohort, result.first]] += 1
      counts[[:literal_tail, cohort, result.first]] += 1 if tails(body.body).compact.any?
      counts[[:opaque_tail, cohort]] += 1 if baseline && tails(body.body).include?(nil)
      counts[[:base, result.first]] += 1
      nonlocal = blocks.any? { |block| ResponseRoute.nodes(block).any? { _1.is_a?(Prism::ReturnNode) } }
      counts[[:return_in_block, result.first]] += 1 if nonlocal
      counts[[:yield, result.first]] += 1 unless yields.empty?
      next unless result.first == :extra
      counts[[:label, result.last]] += 1
      counts[[:exit_replay, expanded[id]&.type == result.last]] += 1
      counts[[:explicit, nodes.grep(Prism::ReturnNode).size]] += 1
      counts[[:paths, labels.size]] += 1
      # Enumerate a larger result domain subject to the same literal exits.
      domain = [result.last, "::Other", "nil", "::Integer"].uniq
      models = domain.product(labels).select { |candidate, exit_label| candidate == exit_label }
      raise if models.empty? || models.any? { |candidate, _| candidate != result.last }
      counts[:survives_domain] += 1
      raise unless Dispatch.classify(labels + [nil]) == [:alternative]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Continuations.new.measure(Input.read(root), counts) }
  p counts
end
