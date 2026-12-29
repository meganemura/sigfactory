# frozen_string_literal: true

require_relative "unseen_evidence"
require_relative "base_premises"

module Chain
  class UnseenOrigins < UnseenEvidence
    def contexts
      result = {}.compare_by_identity
      defs.each do |key,nodes|
        next unless nodes.one? && Prism::StatementsNode === nodes.first.body
        body = nodes.first.body
        parts = ResponseRoute.nodes(body)
        nested = parts.select { |n| %i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(n.type) }
        skip = nested.flat_map { |n| ResponseRoute.nodes(n) }.to_set
        writes = parts.select { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.group_by(&:name)
        parts.grep(Prism::CallNode).each { |call| result[call] = [key,body,writes] unless skip.include?(call) }
      end
      result
    end

    def evidence(expr,context,base)
      return :expression if BasePremises.tags(expr)
      return :outside unless context
      key,body,writes = context
      case expr
      when Prism::LocalVariableReadNode
        assignments = writes.fetch(expr.name,[])
        return :local unless assignments.one?
        node = assignments.first
        return :local unless Prism::LocalVariableWriteNode === node && body.body.include?(node) &&
          node.location.end_offset <= expr.location.start_offset && BasePremises.tags(node.value)
        :assigned
      when Prism::InstanceVariableReadNode
        !key[1] && base.include?(field(key,expr.name)) ? :base : :field
      when Prism::CallNode
        dest = origin(expr,key)
        return :constructor if dest && dest.last == "initialize" && expr.name == :new
        dest && base.include?(method_id(dest)) ? :base : :send
      else :other
      end
    end

    def self.report(data,projects,roots)
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        wanted = DirectCensus.rows(row).select { |_,es| es.all? { |e| e.stop == :no_visible_call } }.keys.to_set
        scan = new
        contexts = nil
        base = Minimum.new(row.first).close([]).select do |id|
          tags,types = ScoreProvenance.new(row,Set.new).trace(id)
          types.one? && !tags.intersect?(Set[:conversion,:opaque])
        end.to_set
        scan.survey(Prism.parse(Input.read(roots[i])).value,wanted) do |id,key,params,param,calls|
          contexts ||= scan.contexts
          matches = calls.filter_map do |call|
            binding = Binding.match(params,call)
            next unless Hash === binding
            context = contexts[call]
            kind,expr = binding.fetch(param.name)
            source = kind == :actual ? scan.evidence(expr,context,base) : :default
            [source,context && scan.origin(call,context.first) == key]
          end
          kinds = matches.map(&:first).uniq
          groups[kinds.one? ? kinds.first : :mixed] << [i,id]
          groups[:lexical] << [i,id] if matches.any?(&:last)
          anchors = kinds & %i[expression assigned base constructor]
          groups[:any_anchor] << [i,id] if anchors.any?
          groups[:all_anchored] << [i,id] if matches.size == calls.size && anchors.size == kinds.size
          groups[:unbound_also] << [i,id] if matches.size < calls.size
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
