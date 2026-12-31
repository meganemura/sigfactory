# frozen_string_literal: true

require "prism"

EXCLUDED = %i[return_node break_node next_node redo_node retry_node ensure_node
              rescue_node block_node lambda_node def_node splat_node].freeze

def guard?(node)
  case node
  when Prism::IfNode then return false if node.subsequent
  when Prism::UnlessNode then return false if node.else_clause
  else return false
  end
  body = node.statements&.body
  body&.one? && body.first.is_a?(Prism::ReturnNode)
end

counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |file|
  result = Prism.parse_file(file)
  raise file unless result.success?

  lines = File.readlines(file)
  nodes = [result.value]
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::DefNode)

    counts[:definitions] += 1
    next unless node.body.is_a?(Prism::StatementsNode)

    body = node.body.body
    guards = body.take_while { |s| guard?(s) }
    next if guards.empty?

    counts[:guarded] += 1
    next unless guards.size + 1 == body.size

    counts[:single_tail] += 1
    answers = guards.map { |g| g.statements.body.first.arguments }
    next if answers.compact.any? { |a| a.arguments.size != 1 }

    parts = guards.map(&:predicate) + answers.compact + [body.last]
    parts.each { |n| parts.concat(n.compact_child_nodes) }
    next if parts.any? { |n| EXCLUDED.include?(n.type) }

    counts[:candidates] += 1
    line = node.location.start_line > 1 ? lines.fetch(node.location.start_line - 2).strip : ""
    counts[:typed_comment] += 1 if line.start_with?("#:")
    counts[:untyped_result] += 1 if line.match?(/\A#:.+-> untyped\z/)
    counts[:bare] += 1 if answers.include?(nil)
    counts[:multiple] += 1 if guards.size > 1
    counts[:unless] += 1 if guards.any? { |g| g.is_a?(Prism::UnlessNode) }
  end
end
p counts
