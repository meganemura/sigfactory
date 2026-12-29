# frozen_string_literal: true

require_relative "dispatch"

class Arguments < Chain::Source
  LITERALS = { string_node: "::String", integer_node: "::Integer", symbol_node: "::Symbol",
               true_node: "true", false_node: "false", nil_node: "nil" }.freeze

  def initialize
    super
    initialize_mode(%i[branch short_circuit receiver])
    @calls = {}.compare_by_identity
  end

  def edge(target, kind, key, expr, requires = [])
    result = super
    if expr.is_a?(Prism::CallNode)
      row = graph.rows.fetch(target).last
      @calls[row] = expr if row.message
    end
    result
  end

  def projection(key)
    bodies = defs.fetch(key, [])
    return unless bodies.one? && parameters.key?(key)
    statements = bodies.first.body
    return unless statements.is_a?(Prism::StatementsNode) && statements.body.one?
    read = statements.body.first
    return unless read.is_a?(Prism::LocalVariableReadNode) && read.depth.zero?
    parameters.fetch(key).index(parameter_id(key, read.name))
  end

  def substitute(key, call)
    index = projection(key)
    return unless index
    args = call.arguments&.arguments || []
    return unless args.size == parameters.fetch(key).size
    return if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
    LITERALS[args.fetch(index).type]
  end

  def measure(source, counts)
    scan(Prism.parse(source).value)
    closed = build.close
    instances = defs.keys.reject { _1[1] }
    owners = instances.group_by(&:last)
    counts[:definitions] += instances.size
    counts[:projections] += instances.count { projection(_1) }
    graph.rows.each do |id, edges|
      next unless edges.any?(&:message)
      outputs = []
      matched = false
      supplied = false
      edges.each do |row|
        unless row.message
          outputs << (row.literal || closed[row.source]&.type)
          next
        end
        call = @calls.fetch(row)
        fixed = closed[row.source]&.type
        choices = fixed ? [[fixed, false, row.message]] : owners.fetch(row.message, [])
        counts[:sends] += 1
        counts[:arguments] += 1 if call.arguments
        counts[:literal_argument] += 1 if call.arguments&.arguments&.any? { LITERALS.key?(_1.type) }
        counts[:with_owner] += 1 if call.arguments && choices.any?
        choices.each do |key|
          matched ||= !!projection(key)
          actual = substitute(key, call)
          supplied ||= !!actual
          outputs << (projection(key) ? actual : closed[method_id(key)]&.type)
        end
      end
      counts[:matched] += 1 if matched
      counts[:supplied] += 1 if supplied
      answer = Dispatch.classify(outputs, known_receiver: closed.key?(id))
      counts[[:lexical, answer.first]] += 1
      wide = Dispatch.classify(outputs + [nil])
      counts[[:open, wide.first]] += 1
      raise if answer.first == :extra && wide.first != :alternative
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Arguments.new.measure(Input.read(root), counts) }
  p counts
end
