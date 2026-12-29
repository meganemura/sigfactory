# frozen_string_literal: true

require_relative "private_inputs"
require_relative "call_shapes"

module Chain
  class IntermediateRows < CallShapes
    def edge(target,kind,key,expr,requires = [])
      before = graph.rows.fetch(target,[]).size
      result = super
      if Prism::CallNode === expr && graph.rows.fetch(target,[]).size > before
        @outputs ||= {}.compare_by_identity
        (@outputs[expr] ||= Set.new) << target
      end
      result
    end

    def status(node,target,rows)
      return :unknown unless node
      outputs = @outputs&.fetch(node,nil)
      return :inline unless outputs
      return :independent if outputs.any? { |key| key != target && rows.key?(key) }
      :not_independent
    end

    def self.report(pairs,projects)
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      nodes = {}.compare_by_identity
      PrivateInputs.report(data,projects) do |inputs|
        inputs.fetch([:reason,:path_check]).each do |id,checks|
          states = checks.filter_map do |app,_,fee|
            target,index,step = JSON.parse(fee.delete_prefix("review:"))
            next if step.zero?
            request = runs[app][5].fetch(target).fetch(index)
            node = scans[app].call_sites(request)&.fetch(step-1)
            nodes[node] = true if node
            state = scans[app].status(node,target,data[app].first.rows)
            counts[state] += 1
            state
          end
          groups[states.uniq.sort] << id unless states.empty?
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p counts,nodes.size
    end
  end
end
