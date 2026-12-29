# frozen_string_literal: true

require_relative "allocation_pool"
require_relative "../input"

module Chain
  module SyntaxExits
    def self.tails(node)
      case node
      when nil then [:nil_node]
      when Prism::StatementsNode then tails(node.body.last)
      when Prism::ParenthesesNode then tails(node.body)
      when Prism::IfNode then tails(node.statements) | tails(node.subsequent)
      when Prism::UnlessNode then tails(node.statements) | tails(node.else_clause)
      when Prism::ElseNode then tails(node.statements)
      when Prism::CaseNode
        node.conditions.reduce(tails(node.else_clause)) { |out,c| out | tails(c.statements) }
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then tails(node.value)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        args.size > 1 ? [:multiple] : tails(args.first)
      when Prism::CallNode
        return [:send] unless node.attribute_write? && node.arguments
        tails(node.arguments.arguments.last) | (node.safe_navigation? ? [:nil_node] : [])
      else
        [node.type]
      end
    end

    def self.screen(definition)
      body = definition.body
      nodes = body ? ResponseRoute.nodes(body) : []
      exits = nodes.grep(Prism::ReturnNode)
      values = exits.reduce(tails(body)) { |out,r| out | tails(r) }
      family = if values.all? { |v| AllocationPool::LITERALS.key?(v) }
                 (values & [:hash_node,:array_node,:range_node]).empty? ? :scalar : :container
               elsif values.include?(:send)
                 :send
               else
                 :other
               end
      [family,nodes.grep(Prism::CallNode).any?(&:attribute_write?)]
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(g,ids,_,_,missing,_),i|
          scan = Source.new
          scan.scan(Prism.parse(Input.read(roots[i])).value)
          defs = scan.defs.to_h { |key,rows| [scan.method_id(key),rows] }
          paid = chosen.filter_map { |a,k| k if a == i }.to_set
          model = Minimum.new(g)
          ((ids - missing).to_set & model.forced - model.close(paid)).each do |id|
            next unless id.start_with?("m:")
            rows = defs.fetch(id,[])
            yield rows.first,g.rows.fetch(id) if block_given? && rows.one? && screen(rows.first).first == :scalar
            groups[rows.one? ? screen(rows.first) : [:missing]] << [i,id]
          end
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(3).to_a
  runs = pairs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::SyntaxExits.report(data,pairs.map(&:first),pairs.map(&:last))
end
