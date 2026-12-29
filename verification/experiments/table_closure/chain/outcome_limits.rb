# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class OutcomeLimits < Source
    def self.leaves(node)
      case node
      when Prism::StatementsNode then leaves(node.body.last)
      when Prism::ParenthesesNode then leaves(node.body)
      when Prism::IfNode, Prism::UnlessNode
        leaves(node.statements) + leaves(node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause)
      when Prism::ElseNode then leaves(node.statements)
      when Prism::CaseNode
        node.conditions.flat_map { leaves(_1.statements) } + leaves(node.else_clause)
      when Prism::BeginNode
        result = leaves(node.else_clause || node.statements)
        handler = node.rescue_clause
        while handler
          result += leaves(handler.statements)
          handler = handler.subsequent
        end
        result
      when Prism::RescueModifierNode then leaves(node.expression) + leaves(node.rescue_expression)
      when Prism::AndNode, Prism::OrNode then leaves(node.left) + leaves(node.right)
      when Prism::ReturnNode then []
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then leaves(node.value)
      when Prism::CallNode
        if node.attribute_write? && node.arguments && !node.safe_navigation? &&
           node.arguments.arguments.none? { _1.is_a?(Prism::SplatNode) }
          leaves(node.arguments.arguments.last)
        else
          [node]
        end
      else [node]
      end
    end

    def self.form(node)
      return :literal if !node || Binding::LITERALS.key?(node.type) ||
        %i[float_node interpolated_string_node interpolated_symbol_node regular_expression_node].include?(node.type)
      return :container if %i[array_node hash_node].include?(node.type)
      return :self if node.is_a?(Prism::SelfNode)
      return :other unless node.is_a?(Prism::CallNode) && !node.safe_navigation?
      return :comparison if %i[! == != === < > >= <= =~ !~].include?(node.name)
      return :predicate if node.name.to_s.end_with?("?")
      return :conversion if Results::CONVERT.key?(node.name)
      return :raise if %i[raise fail].include?(node.name)
      :other
    end

    def self.classify(node)
      parts = ResponseRoute.nodes(node)
      return if parts.any? { |n| n != node && %i[def_node class_node module_node singleton_class_node].include?(n.type) }
      exits = parts.grep(Prism::ReturnNode)
      values = leaves(node.body)
      exits.each do |exit_node|
        args = exit_node.arguments&.arguments || []
        return if args.size > 1 || args.first.is_a?(Prism::SplatNode)
        values.concat(leaves(args.first))
      end
      kinds = values.map { form(_1) }.uniq
      return if kinds.empty? || kinds.include?(:other)
      kinds.delete(:literal) if kinds.size > 1
      kinds.one? ? kinds.first : :mixed
    end

    def self.groups(root)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.defs.filter_map do |key,nodes|
        next unless nodes.one? && key.last != "initialize"
        kind = classify(nodes.first)
        [scan.method_id(key),kind] if kind
      end.to_h
    end

    # Alternate proof of the outcome. Retain unrelated targets.
    def self.grant(data,groups,eligible)
      data.zip(groups).map do |(g,ids,extra,fees,missing,stops),group|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        group.each do |id,kind|
          next unless eligible.include?(kind) && g.rows.key?(id)
          copy.rows[id] = []
          copy.add(id,:grant,literal: :available)
        end
        [copy,ids,extra,fees,missing,stops]
      end
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      kinds = counts.keys.to_h { |k| [k,[k]] }.merge(all: counts.keys, calls: %i[comparison predicate conversion])
      kinds.transform_values { |eligible| PaidLimits.measure(grant(data,groups,eligible),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map { |root,_| Chain::OutcomeLimits.groups(root) }
  Chain::PaidLimits.report(data, Chain::OutcomeLimits.trials(data,groups), pairs.map(&:last))
end
