# frozen_string_literal: true

require_relative "callback_hosts"
require_relative "response_arms"

module Chain
  module CallbackExits
    def self.control?(call)
      !!call.breadth_first_search do |node|
        %i[return_node next_node break_node retry_node redo_node rescue_node
           rescue_modifier_node ensure_node].include?(node.type) ||
          (Prism::CallNode === node && %i[raise fail throw exit abort].include?(node.name))
      end
    end

    def self.report(data,scans,tables,projects)
      groups = Hash.new { |h,k| h[k] = {} }
      CallbackHosts.report(data,scans,tables,projects) do |key,id,calls|
        groups[key][id] = calls
      end
      groups.values.max_by(2,&:size).each do |rows|
        raise "Recheck callback family" unless rows.values.flatten.all? { |call| call.name == :respond_to }
        p rows.values.map { |calls| calls.flat_map { |c| ResponseArms.arms(c) }.uniq.sort }.tally
        p rows.values.count { |calls| calls.any? { |c| control?(c) } }
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  tables = inputs.map { |_,_,dir,_| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  runs,scans = inputs.map { |root,project,_,_| Chain::CallbackHosts.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CallbackExits.report(data,scans,tables,inputs.map(&:last))
end
