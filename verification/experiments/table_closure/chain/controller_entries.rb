# frozen_string_literal: true

require_relative "early_returns"
require_relative "bundled_sites"

module Chain
  # Conditional on the shipped member assumptions. A container identity
  # never supplies the type of a value selected from external input.
  class ControllerEntries < EarlyArguments
    attr_reader :entry_sites

    def prepare_entries(extra,parsed,pins,project)
      sites = BundledSites.new(parsed,self)
      candidates = extra.select { |t| t.start_with?('external:[["::ActionController::') }
      checked = BundledNullary.load(project).trial(candidates,self,pins,project)
      @entries = checked.select do |token,value|
        Array === value && value.first.start_with?("::") && sites.evidence(token).first == :nullary
      end
    end

    def shared_result(owner,eigen,call)
      existing = super
      return existing if existing
      return if eigen || call.arguments || call.block || call.attribute_write?
      token = "external:" + JSON.generate([["::#{owner}",false,call.name.to_s],nil])
      entry = @entries&.[](token) or return
      (@entry_sites ||= Set.new) << call.location.start_offset
      @needs << :controller_entry_contract
      Set[entry.first]
    end

    # Count dispatch opportunities on the original graph. This is not
    # a review waiver: a path fee also stands for result availability.
    def first_steps(graph,fees,demands)
      fees.grep(/^review:\[/).filter_map do |fee|
        id,index,step = JSON.parse(fee.delete_prefix("review:"))
        next unless step.zero? && graph.rows.fetch(id,[]).any? { |e| e.source == fee }
        root,*_,messages = demands.fetch(id).fetch(index)
        next unless root&.start_with?('external:[["::ActionController::')
        entry = @entries[root]
        next :unknown unless entry
        name = messages.first
        next :unresolved if !name || name == "method_missing"
        _,_,info = lookup(entry.first.delete_prefix("::"),false,name)
        info == 0 || (Array === info && info[2] == name) ? :located : :unresolved
      end.tally
    end
  end
end
