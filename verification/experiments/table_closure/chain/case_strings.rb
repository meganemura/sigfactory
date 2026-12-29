# frozen_string_literal: true

require_relative "direct_summary"

module Chain
  module CaseStrings
    # Conditions may fail or raise. On normal completion only a selected
    # arm supplies the result. Exclude non-local exits and nested scopes.
    def self.match?(definition)
      body = definition.body
      return false unless Prism::StatementsNode === body && body.body.one?
      expr = body.body.first
      return false unless Prism::CaseNode === expr && expr.else_clause
      allowed = %i[case_node when_node else_node statements_node string_node
                   range_node constant_path_node constant_read_node integer_node
                   instance_variable_read_node call_node]
      return false unless ResponseRoute.nodes(expr).all? { |n| allowed.include?(n.type) }
      [*expr.conditions,expr.else_clause].all? do |arm|
        list = arm.statements&.body
        list && list.one? && Prism::StringNode === list.first
      end
    end

    def self.extend_row(row,tree)
      graph,*rest = row
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      scan = Source.new
      scan.scan(tree)
      scan.defs.each do |key,nodes|
        next unless nodes.one? && key.last != "initialize"
        id = scan.method_id(key)
        edges = graph.rows.fetch(id,[])
        next unless edges.one? && edges.first.kind == :return && edges.first.stop == :expression
        next unless match?(nodes.first)
        copy.rows[id] = [edges.first.with(stop: nil,literal: "::String")]
      end
      [copy,*rest]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  trial = data.each_with_index.map do |row,i|
    Chain::CaseStrings.extend_row(row,Prism.parse(Input.read(inputs[i].first)).value)
  end
  results = {original: data, strings: trial}.transform_values { |set| Chain::PaidLimits.measure(set,nil) }
  Chain::PaidLimits.report(data,results,inputs.map(&:last))
end
