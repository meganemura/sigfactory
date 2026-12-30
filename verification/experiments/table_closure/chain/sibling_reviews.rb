# frozen_string_literal: true

require_relative "product_baseline"
require_relative "source"
require_relative "requirements"
require "json"

module Chain
  # The paid proposition is that this one call reaches the named method
  # and covers all callers. No other call or operand dispatch is covered.
  class SiblingReviews < Source
    attr_reader :audit

    def forwarded?(body,expr)
      return false unless Prism::LocalVariableReadNode===expr
      params = body.parameters
      return false unless params && params.compact_child_nodes.count { |p|
        p.respond_to?(:name) && p.name==expr.name &&
          %i[required_parameter_node optional_parameter_node required_keyword_parameter_node optional_keyword_parameter_node].include?(p.type)
      }==1
      depth = 0
      ResponseRoute.nodes(body).each do |n|
        return false if n!=body && %i[def_node class_node module_node lambda_node singleton_class_node match_write_node].include?(n.type)
        return false if Prism::CallNode===n && Requirements::REFLECTION.include?(n.name)
        return false if n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==expr.name
        next unless Prism::BlockNode===n && n.location.start_offset<=expr.location.start_offset &&
          n.location.end_offset>=expr.location.end_offset
        return false if n.locals.include?(expr.name)
        depth += 1
      end
      depth==expr.depth
    end

    def apply(model)
      @audit = {}
      calls = Hash.new { |h,k| h[k]=[] }
      defs.each do |scope,bodies|
        bodies.each do |body|
          ResponseRoute.nodes(body).grep(Prism::CallNode).each do |call|
            dest = origin(call,scope)
            calls[dest] << [scope,body,call] if dest
          end
        end
      end
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      defs.each do |dest,bodies|
        next unless bodies.one? && calls[dest].one?
        scope,body,call = calls[dest].first
        next unless defs[scope].one? && (!call.receiver || Prism::SelfNode===call.receiver)
        next if call.safe_navigation? || call.block || call.attribute_write?
        params = bodies.first.parameters&.compact_child_nodes
        args = call.arguments&.arguments
        next unless params && args && params.size==args.size && params.size>1
        next unless params.all? { |p| Prism::RequiredParameterNode===p } && params.map(&:name).uniq.size==params.size
        next if args.any? { |a| %i[splat_node forwarding_arguments_node keyword_hash_node].include?(a.type) }
        pairs = params.zip(args).filter_map do |p,arg|
          id = parameter_id(dest,p.name)
          token = "dispatch:"+JSON.generate([id,0])
          next unless model.targets.include?(id) && prices[token]==:review
          edge,gate,*others = graph.rows.fetch(id,[])
          next unless others.empty? && gate&.kind==:gate && gate.source==token && gate.requires.empty?
          next unless edge.kind==:pass && edge.requires.count(:dispatch)==1 && edge.requires.include?(:all_calls)
          next unless forwarded?(body,arg) && parameter_id(scope,arg.name)==edge.source
          [id,edge,gate]
        end
        next if pairs.size<2
        shared = "review:siblings:"+JSON.generate([method_id(dest),method_id(scope),call.location.start_offset])
        next if prices.key?(shared) || graph.rows.key?(shared)
        prices[shared] = :review
        graph.add(shared,:review,stop: :outside)
        pairs.each do |id,edge,gate|
          audit[id] = [gate.source,shared]
          graph.rows[id] = [edge.with(requires:edge.requires | [:sibling_review]),gate.with(source:shared)]
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
