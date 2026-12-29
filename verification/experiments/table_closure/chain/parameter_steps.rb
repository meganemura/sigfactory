# frozen_string_literal: true

require_relative "wide_paths"
require_relative "field_lookup"

module Chain
  class ParameterSteps
    OWNER = "::ActionController::Parameters"

    def self.indexed?(modules,name)
      kind,dest,info = FieldLookup.first(modules,[OWNER,false,name])
      kind == :gem && dest == [OWNER,false,name] && info[2] == name &&
        info[1].is_a?(Integer) && info.first.end_with?("/action_controller/metal/strong_parameters.rb")
    end

    def self.groups(row,run,project)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      roots = WidePaths.groups(row,run)
      run[5].filter_map do |id,requests|
        steps = requests.each_with_index.flat_map do |request,i|
          next [] unless roots[request.first] == :parameters
          fees = PathPrice.keys(id,i,request,false)
          first = indexed?(modules,request.last.first) ? :indexed : :unknown
          fees.each_with_index.map { |fee,j| [fee,j.zero? ? first : :later] }
        end
        [id,steps] unless steps.empty?
      end.to_h
    end

    def self.trials(data,groups)
      p groups.flat_map { |g| g.values.flatten(1).map(&:last) }.tally
      %i[indexed later].to_h do |kind|
        plans = groups.map do |g|
          g.transform_values { |steps| [kind,steps.select { _1.last == kind }.map(&:first)] }
        end
        [kind,PaidLimits.measure(RootLimits.relax(data,plans,kind),nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ParameterSteps.groups(data[i],runs[i],pair.last) }
  Chain::PaidLimits.report(data, Chain::ParameterSteps.trials(data,groups), pairs.map(&:last))
end
