# frozen_string_literal: true

require_relative "nominal_arguments"

module Chain
  class PaidReceivers < NominalSeeds
    # Symbolic replay, independent of scoring. A token stands for a single
    # consistent class hypothesis across every use. No class is inferred.
    def origins(graph,paid)
      result = paid.reject { |id| id.start_with?("review:") }.to_h { |id| [id,id] }
      loop do
        before = result.size
        graph.rows.each do |id,edges|
          next if result.key?(id) || edges.empty?
          next unless edges.all? do |edge|
            %i[return write pass].include?(edge.kind) && !edge.message &&
              !edge.requires.include?(:free_result) && result.key?(edge.source)
          end
          roots = edges.map { |edge| result.fetch(edge.source) }.uniq
          result[id] = roots.first if roots.one?
        end
        return result if result.size == before
      end
    end

    def groups(graph,paid,demands)
      inputs = origins(graph,paid)
      groups = Hash.new { |h,k| h[k] = {} }
      demands.each do |id,requests|
        requests.each_with_index do |request,i|
          root = inputs[request.first]
          next unless root
          fee = PathPrice.keys(id,i,request,false).first
          next unless paid.include?(fee) && graph.rows.fetch(id,[]).any? { |e| e.kind == :gate && e.source == fee }
          groups[root][fee] = request.last.first
        end
      end
      groups
    end

    def destinations(messages,name)
      return unless @modules.dig(name,"class") && Graph.exact?("::#{name}")
      messages.uniq.to_h do |message|
        return if %w[method_missing send __send__ public_send eval].include?(message)
        dest = lookup(name,false,message)
        return unless dest && (dest.last == 0 || (Array === dest.last && dest.last[2] == message))
        [message,dest]
      end
    end

    def scenarios(groups)
      groups.transform_values do |uses|
        matches = Set.new
        @constants.each do |name|
          matches << name if destinations(uses.values,name)
        end
        matches
      end
    end
  end
end
