# frozen_string_literal: true

require_relative "product_baseline"
require_relative "source"
require_relative "requirements"
require "json"

module Chain
  # Reconstruct the original pass index from the AST. Only the dispatch
  # proposition is common. Coverage stays on the formal and the return
  # still needs every existing premise, including the callee result.
  class JointReviews < Source
    attr_reader :audit

    def edge(target,kind,key,expr,requires=[])
      @arguments[expr] = [target,graph.rows.fetch(target,[]).size] if kind==:pass && expr
      super
    end

    def review(model,id,i)
      token = "dispatch:"+JSON.generate([id,i])
      return unless model.prices[token]==:review
      token if model.graph.rows.fetch(id,[]).one? { |e| e.kind==:gate && e.source==token }
    end

    def matching_fee(model,call,dest)
      args = call.arguments&.arguments || []
      return unless parameters[dest]&.size==args.size
      args.each_with_index do |expr,pos|
        id,i = @arguments[expr]
        next unless id && id==parameters[dest][pos]
        expected = graph.rows.fetch(id)
        next unless expected.all? { |e| e.kind==:pass && !e.stop && e.requires.count(:dispatch)==1 &&
          e.requires.include?(:all_calls) }
        actual = model.graph.rows.fetch(id,[]).reject { |e| e.kind==:gate }
        next unless actual==expected
        fee = review(model,id,i)
        return fee if fee
      end
      nil
    end

    def apply(model)
      @audit = {}
      @arguments = {}.compare_by_identity
      build
      out = Graph.new
      out.rows.merge!(model.graph.rows)
      defs.each do |key,bodies|
        next unless bodies.one?
        id = method_id(key)
        rows = out.rows.fetch(id,[])
        edge = rows.first
        next unless edge && edge.kind==:return && edge.requires.count(:dispatch)==1 &&
          edge.requires.include?(:lexical_self) && rows.drop(1).all? { |e| e.kind==:gate }
        token = review(model,id,0)
        next unless token
        body = bodies.first
        next unless Prism::StatementsNode===body.body
        call = body.body.body.last
        next unless Prism::CallNode===call && (!call.receiver || Prism::SelfNode===call.receiver)
        next if call.block || call.safe_navigation? || call.attribute_write? ||
          Requirements::REFLECTION.include?(call.name) || %i[send __send__ public_send method_missing].include?(call.name)
        dest = origin(call,key)
        next unless defs.fetch(dest,[]).one? && edge.source==method_id(dest)
        next unless graph.rows.fetch(id,[]).one? && graph.rows[id].first.source==edge.source
        fee = matching_fee(model,call,dest)
        next unless fee
        audit[id] = [token,fee]
        out.rows[id] = rows.map do |e|
          if e.equal?(edge)
            e.with(requires:e.requires | [:joint_review])
          elsif e.source==token
            e.with(source:fee)
          else
            e
          end
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,out)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
