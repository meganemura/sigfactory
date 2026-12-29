# frozen_string_literal: true

require_relative "call_shapes"

module Chain
  class ReceiverLimits
    def self.family(key)
      return :expression unless key
      return {"m"=>:result,"v"=>:field,"p"=>:formal}.fetch(key[0]) unless key.start_with?("external:")
      owner,_,name = JSON.parse(key.delete_prefix("external:")).first
      return :params if owner == "::ActionController::StrongParameters" && name == "params"
      return :errors if owner == "::ActiveModel::Validations" && name == "errors"
      return :query if owner == "::ActiveRecord::Querying"
      :other_external
    end

    def self.limits(groups)
      # Each unknown step carries one blocker. Unmapped gates retain :unknown.
      needed = groups.flatten(1).map { |_,steps| steps.flat_map { |values,_| values.grep(Symbol) }.uniq }
      p single: needed.select { |s| s.size == 1 }.flatten.tally, mixed: needed.count { |s| s.size > 1 },
        finite: needed.count(&:empty?), external_only: needed.count { |s| !s.empty? && (s - %i[params errors query other_external]).empty? }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tally = Hash.new(0)
  groups = pairs.map.with_index do |pair,i|
    Chain::ReceiverFlow.groups(pair.last,data[i],runs[i]) do |request|
      values = scans[i].flow(request)
      family = Chain::ReceiverLimits.family(request.first)
      tally[family] += 1
      values.include?(:unknown) ? Set[family] : values
    end
  end
  p tally
  Chain::ReceiverLimits.limits(groups)
end
