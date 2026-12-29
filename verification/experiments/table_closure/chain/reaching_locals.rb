# frozen_string_literal: true

require_relative "residual_blocks"

module Chain
  class ReachingLocals < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      start = graph.rows.fetch(target,[]).size
      result = super
      if Prism::LocalVariableReadNode === expr
        @reads_by_edge ||= {}.compare_by_identity
        graph.rows.fetch(target).drop(start).each do |e|
          @reads_by_edge[e] ||= [expr,key] if e.stop == :local_binding
        end
      end
      result
    end

    def self.flow(n,read,values)
      return values unless n
      throw :found,values if n.equal?(read)
      case n
      when Prism::StatementsNode
        n.body.reduce(values) { |v,child| flow(child,read,v) }
      when Prism::IfNode,Prism::UnlessNode
        before = flow(n.predicate,read,values)
        other = Prism::IfNode === n ? n.subsequent : n.else_clause
        flow(n.statements,read,before) | flow(other,read,before)
      when Prism::ElseNode then flow(n.statements,read,values)
      when Prism::ParenthesesNode then flow(n.body,read,values)
      when Prism::AndNode,Prism::OrNode
        before = flow(n.left,read,values)
        before | flow(n.right,read,before)
      when Prism::LocalVariableWriteNode
        after = flow(n.value,read,values)
        n.name == read.name ? Set[n.value] : after
      else
        nodes = ResponseRoute.nodes(n)
        opaque = nodes.any? { |x| x.type.to_s.match?(/\Alocal_variable_.*(write|target)_node/) && x.name == read.name }
        after = opaque ? values | [:unknown] : values
        throw :found,after if nodes.include?(read)
        after
      end
    end

    def self.scope_risk?(parts,node,read)
      parts.any? { |n| n != node && %i[def_node block_node lambda_node class_node module_node].include?(n.type) }
    end

    def self.sources(node,read)
      return Set[:unknown] unless node && read.depth.zero?
      parts = ResponseRoute.nodes(node)
      return Set[:scope] if scope_risk?(parts,node,read)
      return Set[:unknown] if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      params = node.parameters
      initial = if params && ResponseRoute.nodes(params).any? { |n| n.respond_to?(:name) && n.name == read.name }
                  :parameter
                else :unset end
      catch(:found) { flow(node.body,read,Set[initial]); Set[:unknown] }
    end

    def trace(edge)
      read,key = @reads_by_edge[edge]
      return Set[:unknown] unless read && defs.fetch(key).one?
      self.class.sources(defs[key].first,read)
    end

    def self.report(pairs,projects = pairs.map(&:last))
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.any? && edges.all? { |e| e.last == :local_binding }
        inputs = edges.map do |key,j,_|
          scans[i].trace(data[i].first.rows.fetch(key).reject { |e| e.kind == :gate }.fetch(j))
        end
        all = inputs.reduce(Set.new,:|)
        kind = %i[unknown scope unset parameter].find { |s| all.include?(s) }
        kind ||= inputs.any? { |v| v.size > 1 } ? :join : :single
        groups[kind] << [i,id]
        yield i,id,inputs if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::ReachingLocals.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
