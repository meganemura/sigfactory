# frozen_string_literal: true

require_relative "source"

module Chain
  # Source.origin only translates explicit constant receivers to initialize.
  # A factory may also send new to its class implicitly or via self.
  class ReplayCoverage < Source
    def factory_owners
      defs.filter_map do |(owner,singleton,_),nodes|
        next unless singleton
        owner if nodes.any? do |node|
          node.body && node.body.breadth_first_search do |n|
            Prism::CallNode === n && n.name == :new && (!n.receiver || Prism::SelfNode === n.receiver)
          end
        end
      end.to_set
    end

    def restrict(model)
      owners = factory_owners
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      graph.rows.each do |id,edges|
        match = /\Ap:(.+)#initialize\(/.match(id)
        next unless match && owners.include?(match[1])
        next unless edges.any? { |edge| edge.kind == :new && edge.requires.include?(:all_calls) }
        graph.rows[id] = []
        graph.add(id,:pass,stop: :uncovered_factory)
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
