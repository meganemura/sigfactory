# frozen_string_literal: true

require_relative "direct_census"
require_relative "entry_checks"
require_relative "allocation_pool"

module Chain
  class UnseenEvidence < Source
    def self.status(params,param,calls)
      return :no_name if calls.empty?
      values = calls.filter_map do |call|
        bindings = Binding.match(params,call)
        bindings.fetch(param.name).last if Hash === bindings
      end
      return :no_binding if values.empty?
      tags = values.map { |expr| AllocationPool::LITERALS[expr.type] }.compact.uniq
      return :no_literal if tags.empty?
      return :conflict if tags.size > 1
      return :nil_only if tags == ["NilClass"]
      return :partial if values.size != calls.size || values.any? { |expr| !AllocationPool::LITERALS.key?(expr.type) }
      :uniform
    end

    def survey(tree,wanted)
      scan(tree)
      index = ResponseRoute.nodes(tree).grep(Prism::CallNode).group_by(&:name)
      labels = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        names = [key.last.to_sym]
        names << :new if !key[1] && key.last == "initialize"
        calls = names.flat_map { |name| index.fetch(name,[]) }
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          next unless wanted.include?(id)
          labels[id] = self.class.status(params,param,calls)
          yield id,key,params,param,calls if block_given? && labels[id] == :no_literal
        end
      end
      labels
    end

    def self.report(data,projects,roots)
      selected = nil
      PaidLimits.measure(data,nil) { |keys| selected = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        ids = DirectCensus.rows(row).select { |_,es| es.all? { |e| e.stop == :no_visible_call } }.keys.to_set
        root = roots.fetch(i)
        checks = EntryChecks.new.survey(root,ids)
        labels = new.survey(Prism.parse(Input.read(root)).value,ids)
        ids.each do |id|
          groups[labels.fetch(id,:unindexed)] << [i,id]
          groups[[:check,checks.fetch(id,:absent)]] << [i,id]
        end
        model = Minimum.new(row.first)
        paid = selected.filter_map { |app,key| key if app == i }.to_set
        gain = (model.close(paid | ids) - model.close(paid)) & (row[1]-row[4])
        {paid: ids & paid,direct: gain & ids,extra: gain - ids}.each do |k,set|
          set.each { |id| groups[k] << [i,id] }
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
