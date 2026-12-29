# frozen_string_literal: true

require_relative "allocation_pool"
require_relative "indirect_formals"

module Chain
  class DefaultAgreement < Source
    def self.compare(param,bindings)
      return :no_default unless param.respond_to?(:value)
      return :no_named_call if bindings.empty?
      matches = bindings.grep(Hash)
      return :no_match if matches.empty?
      actuals = matches.map { |match| match.fetch(param.name) }.select { |kind,_| kind == :actual }
      return :only_omitted if actuals.empty?
      classes = [param.value,*actuals.map(&:last)].map { |expr| AllocationPool::LITERALS[expr.type] }
      return :unknown_value if classes.include?(nil)
      return :different if classes.uniq.size > 1
      matches.size == bindings.size ? :agree : :other_calls
    end

    def survey(root,targets)
      scan(Prism.parse(Input.read(root)).value)
      calls = defs.values.flatten.flat_map { |node| ResponseRoute.nodes(node).grep(Prism::CallNode) }.uniq.group_by { |c| c.name.to_s }
      result = targets.to_h { |id| [id,:unindexed] }
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        name = key.last == "initialize" && !key[1] ? "new" : key.last
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          next unless result.key?(id)
          result[id] = DefaultAgreement.compare(param,calls.fetch(name,[]).map { |c| Binding.match(params,c) })
        end
      end
      result
    end

    def self.report(data,pairs)
      PaidLimits.measure(data,nil) do |keys|
        rows = data.flat_map.with_index do |(graph,ids,extra,fees,missing,kinds),i|
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          open = (ids - missing).to_set - Minimum.new(graph).close(paid | fees | extra)
          targets = open.select { |id| id.start_with?("p:") && kinds[id] == :parameter_shape }
          new.survey(pairs[i].first,targets).values
        end
        p rows.size,rows.tally
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::DefaultAgreement.report(data,pairs)
end
