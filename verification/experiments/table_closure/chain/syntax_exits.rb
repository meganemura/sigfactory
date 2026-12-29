# frozen_string_literal: true

require_relative "allocation_pool"
require_relative "../input"

module Chain
  module SyntaxExits
    def self.tails(node,expand = false,&send_site)
      visit = ->(child) { tails(child,expand,&send_site) }
      case node
      when Prism::BeginNode
        return [node.type] unless expand
        values = visit.call(node.else_clause || node.statements)
        arm = node.rescue_clause
        while arm
          values |= visit.call(arm.statements)
          arm = arm.subsequent
        end
        values
      when Prism::AndNode, Prism::OrNode
        expand ? visit.call(node.left) | visit.call(node.right) : [node.type]
      when Prism::InstanceVariableOrWriteNode, Prism::IndexOrWriteNode, Prism::CallOrWriteNode
        expand ? [:previous_value] | visit.call(node.value) : [node.type]
      when nil then [:nil_node]
      when Prism::StatementsNode then visit.call(node.body.last)
      when Prism::ParenthesesNode then visit.call(node.body)
      when Prism::IfNode then visit.call(node.statements) | visit.call(node.subsequent)
      when Prism::UnlessNode then visit.call(node.statements) | visit.call(node.else_clause)
      when Prism::ElseNode then visit.call(node.statements)
      when Prism::CaseNode
        node.conditions.reduce(visit.call(node.else_clause)) { |out,c| out | visit.call(c.statements) }
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then visit.call(node.value)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        args.size > 1 ? [:multiple] : visit.call(args.first)
      when Prism::CallNode
        unless node.attribute_write? && node.arguments
          send_site&.call(node)
          return [:send]
        end
        visit.call(node.arguments.arguments.last) | (node.safe_navigation? ? [:nil_node] : [])
      else
        [node.type]
      end
    end

    def self.screen(definition,detail: false)
      body = definition.body
      nodes = body ? ResponseRoute.nodes(body) : []
      exits = nodes.grep(Prism::ReturnNode)
      values = exits.reduce(tails(body)) { |out,r| out | tails(r) }
      if detail == :sites
        sites = {}
        record = ->(n) { sites[[n.location.start_offset,n.location.end_offset]] = n.name }
        paths = [body,*exits].flat_map { |n| tails(n,true,&record) }.uniq
        if (paths - AllocationPool::LITERALS.keys) == [:send]
          return [values.include?(:send) ? :visible : :hidden,sites.size,sites.values.uniq.size]
        end
        return [:remaining]
      end
      if detail && !values.include?(:send)
        unresolved = values.uniq - AllocationPool::LITERALS.keys
        unless unresolved.empty?
          if detail == :expanded
            paths = exits.reduce(tails(body,true)) { |out,r| out | tails(r,true) }
            return [:other,*(paths.uniq - AllocationPool::LITERALS.keys).sort]
          end
          return [:other,*unresolved.sort]
        end
      end
      family = if values.all? { |v| AllocationPool::LITERALS.key?(v) }
                 (values & [:hash_node,:array_node,:range_node]).empty? ? :scalar : :container
               elsif values.include?(:send)
                 :send
               else
                 :other
               end
      [family,nodes.grep(Prism::CallNode).any?(&:attribute_write?)]
    end

    def self.report(data,roots,projects,detail: false)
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
            yield rows.first,g.rows.fetch(id) if block_given? && detail != :sites && rows.one? && screen(rows.first).first == :scalar
            label = rows.one? ? screen(rows.first,detail: detail) : [:missing]
            yield i,id,label if block_given? && detail == :sites
            groups[label] << [i,id]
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
  Chain::SyntaxExits.report(data,pairs.map(&:first),pairs.map(&:last),detail: {"1"=>:expanded,"sites"=>:sites}.fetch(ENV["EXPAND"],true))
end
