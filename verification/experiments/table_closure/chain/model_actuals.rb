# frozen_string_literal: true

require_relative "model_parameters"
require_relative "allocation_pool"

module Chain
  class ModelActuals < ModelParameters
    def self.screen(params,param,calls)
      values = calls.filter_map do |call|
        bindings = Binding.match(params,call)
        bindings.fetch(param.name).last if Hash === bindings
      end
      return :no_site if calls.empty?
      return :unsupported if values.empty?
      return :nil if values.any? { |v| Prism::NilNode === v }
      return :literal if values.any? { |v| AllocationPool::LITERALS.key?(v.type) }
      values.size == calls.size ? :unknown : :partial
    end

    def analyze(root,row,dir)
      groups = survey(root,row,dir)
      calls = defs.values.flatten.flat_map { |n| ResponseRoute.nodes(n).grep(Prism::CallNode) }.uniq.group_by { |n| n.name.to_s }
      defs.flat_map do |key,nodes|
        next [] unless nodes.one? && (params = nodes.first.parameters)
        name = key.last == "initialize" && !key[1] ? "new" : key.last
        params.compact_child_nodes.filter_map do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          next unless groups[id] == :visible
          [id,ModelActuals.screen(params,param,calls.fetch(name,[]))]
        end
      end.to_h
    end

    def self.report(data,pairs,dirs)
      sets = data.map.with_index { |row,i| new.analyze(pairs[i].first,row,dirs[i]) }
      base,followers = PaidLimits.measure(data,nil,reserved:4)
      rows = sets.flat_map.with_index { |set,i| set.reject { |id,_| base.include?([i,id]) || followers.include?([i,id]) }.values }
      p sets.flat_map(&:values).tally,rows.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(3).map { |root,project,_| [root,project] }
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ModelActuals.report(data,pairs,ARGV.each_slice(3).map(&:last))
end
