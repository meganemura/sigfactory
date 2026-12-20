# frozen_string_literal: true

require "json"
require_relative "finding_candidates"

# A static census. Never executes the application or certifies a finding.
module FindingGaps
  module_function

  def bare?(node) = node.is_a?(Prism::CallNode) && node.variable_call?

  def walk(node, path = [], &block)
    yield node, path
    node.compact_child_nodes.each { |child| walk(child, path + [node], &block) }
  end

  def shape(node)
    case node
    when Prism::CallNode then "call:#{node.name}"
    when Prism::LocalVariableWriteNode then shape(node.value)
    else node.type.to_s.delete_suffix("_node")
    end
  end

  def barriers(method, path, call, index, read, bodies)
    reasons = {}
    reasons["parameters"] = true if method.parameters
    body = method.body
    if !path.include?(body)
      reasons["context"] = "method_header"
    elsif body.is_a?(Prism::StatementsNode)
      nodes = body.body
      statement = path[path.index(body) + 1] || call
      pos = nodes.index(statement)
      local = statement.is_a?(Prism::LocalVariableWriteNode) && statement.value.equal?(call)
      unless statement.equal?(call) || (local && nodes.size > 1)
        reasons["context"] = statement.type.to_s.delete_suffix("_node")
      end
      prior = nodes.take(pos)
      failed = prior.each_index.find { |i| !FindingCandidates.steps_for(prior.take(i + 1), [], bodies) }
      reasons["prior_statement"] = shape(prior[failed]) if failed
    else
      reasons["context"] = shape(body)
    end
    reasons["block"] = true if call.block
    reasons["safe_navigation"] = true if call.safe_navigation?
    reasons["operator"] = call.name.to_s unless call.name.to_s.match?(/\A[a-z_]\w*[!?]?\z/)
    receiver = call.receiver
    unless !receiver || receiver.is_a?(Prism::SelfNode) ||
           (receiver.is_a?(Prism::ConstantReadNode) && receiver.name.to_s.match?(/\A[A-Z]\w*\z/))
      reasons["receiver"] = shape(receiver)
    end
    args = call.arguments.arguments
    earlier = args.take(index)
    if earlier.any? { bare?(_1) }
      reasons["earlier_bare"] = earlier.find { bare?(_1) }.name.to_s
    elsif !earlier.empty?
      allowed = if prior && nodes.size > 1 && !failed
                  FindingCandidates.steps_for(prior, earlier, bodies)
                else
                  earlier.all? { FindingCandidates.literal?(_1) }
                end
      reasons["prior_argument"] = shape(earlier.find { !FindingCandidates.literal?(_1) }) unless allowed
    end
    reasons["recursive"] = true if read.name == method.name
    reasons["identifier"] = true unless read.name.to_s.match?(/\A[a-z_]\w*\z/)
    reasons["splat"] = true if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
    reasons
  end

  def analyze(text, file)
    actual = [true, :sequence, :readers].flat_map do |mode|
      FindingCandidates.extract(text, file, general: mode)
    end
    program = Prism.parse(text).value
    rows = []
    walk(program) do |call, path|
      next unless call.is_a?(Prism::CallNode) && call.arguments
      call.arguments.arguments.each_with_index do |arg, index|
        next unless bare?(arg)
        method = path.reverse.find { _1.is_a?(Prism::DefNode) }
        # Program > statements > top-level class > statements > direct def.
        owner = path[2]
        row = { file: file, line: arg.location.start_line, column: arg.location.start_column,
                outer: call.name.to_s, arg: arg.name.to_s, index: index }
        rows << row
        unless method && !method.receiver && owner.is_a?(Prism::ClassNode) &&
               owner.constant_path.is_a?(Prism::ConstantReadNode) && path[4].equal?(method) &&
               owner.body.is_a?(Prism::StatementsNode)
          row[:outside] = !method ? "outside_method" : method.receiver ? "singleton" : "owner_or_wrapper"
          next
        end
        row[:key] = "#{owner.name}##{method.name}"
        row[:definition] = method.location.start_line
        row[:direct_definition] = owner.body.body.grep(Prism::DefNode).any? { !_1.receiver && _1.name == arg.name }
        row[:barriers] = barriers(method, path, call, index, arg, FindingCandidates.reader_bodies(owner))
      end
    end
    expected = rows.select { _1[:barriers] == {} }.map { _1.values_at(:key, :definition, :line, :arg, :index) }
    observed = actual.map { _1.values_at("key", "definition", "line", "arg", "index") }
    raise "scanner disagreement in #{file}: #{expected.inspect} vs #{observed.inspect}" unless expected.sort == observed.sort
    rows
  end

  # Separate denominator. No inference about nullability or dispatch is made.
  def receivers(text, file)
    Prism.parse(text).value.statements.body.grep(Prism::ClassNode).flat_map do |owner|
      next [] unless owner.constant_path.is_a?(Prism::ConstantReadNode) && owner.body.is_a?(Prism::StatementsNode)
      associations = owner.body.body.grep(Prism::CallNode).filter_map do |macro|
        arg = macro.arguments&.arguments&.first
        arg.unescaped if !macro.receiver && macro.name == :belongs_to && arg.is_a?(Prism::SymbolNode)
      end
      owner.body.body.grep(Prism::DefNode).filter_map do |method|
        next if method.receiver || method.parameters || !method.body.is_a?(Prism::StatementsNode)
        nodes = method.body.body
        call = nodes.first
        call = call.value if call.is_a?(Prism::LocalVariableWriteNode)
        next unless call.is_a?(Prism::CallNode) && bare?(call.receiver)
        name = call.receiver.name.to_s
        { file: file, line: call.location.start_line, key: "#{owner.name}##{method.name}",
          receiver: name, outer: call.name.to_s, safe: call.safe_navigation?,
          belongs_to: associations.include?(name), simple: nodes.one? && nodes.first.equal?(call) &&
          !call.arguments && !call.block && !call.safe_navigation? }
      end
    end
  end

  def summary(rows)
    scoped = rows.reject { _1.key?(:outside) }
    gates = scoped.map { _1.fetch(:barriers).keys }
    { positions: rows.size, outside: rows.filter_map { _1[:outside] }.tally,
      in_scope: scoped.size, scanner_sites: gates.count(&:empty?),
      first: gates.filter_map(&:first).tally, overlapping: gates.flatten.tally,
      sole: gates.select(&:one?).map(&:first).tally,
      prior_statements: scoped.filter_map { _1[:barriers]["prior_statement"] }.tally,
      multiple: gates.count { _1.size > 1 } }
  end

  def report(root)
    files = Dir.glob("app/models/**/*.rb", base: root)
    raise "missing models in #{root}" if files.empty?
    rows = []
    calls = []
    files.each do |file|
      text = File.binread(File.join(root, file))
      rows.concat(analyze(text, file))
      calls.concat(receivers(text, file))
    end
    { summary: summary(rows), positions: rows, receivers: calls }
  end
end

if $PROGRAM_NAME == __FILE__
  compact = ARGV.delete("--summary")
  abort "supply Rails application roots" if ARGV.empty?
  apps = ARGV.to_h { |root| [root, FindingGaps.report(root)] }
  positions = apps.values.flat_map { _1[:positions] }
  if compact
    apps.each_value do |app|
      app[:sole] = app.delete(:positions).select { _1[:barriers]&.size == 1 }
      calls = app.delete(:receivers)
      app[:receiver_sites] = calls.size
      app[:simple_receivers] = calls.count { _1[:simple] }
      app[:simple_associations] = calls.select { _1[:simple] && _1[:belongs_to] }
    end
  end
  puts JSON.pretty_generate(total: FindingGaps.summary(positions), apps: apps)
end
