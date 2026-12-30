# frozen_string_literal: true

require_relative "marker_rank"
require_relative "marker_audit"

module Chain
  module MarkerExperiment
    def self.score(project,table,document,targets)
      rank = MarkerRank.new.index(project,table,targets)
      document.each do |path,data|
        next unless path.start_with?("app/") && path.end_with?(".rb")
        source = Prism.parse_file(File.join(project,path))
        raise "unknown syntax" unless source.success?
        rank.file(path,source.value,data)
      end
      rank.counts.to_h { |id,exprs| [id,[exprs.size,rank.paths.fetch(id),rank.covered[id].size]] }
    end

    def self.plans(scores,limit: 50)
      rows = scores.flat_map { |app,list| list.map { |id,row| [[app,id],row] } }
      top = rows.sort_by { |key,(n,_,_)| [-n,key] }.first(limit)
      plans = scores.keys.to_h { |app| [app,{both: {},l: {},p: {}}] }
      top.each_with_index do |((app,id),(_,path,_)),i|
        [:both,id[0].to_sym].each do |arm|
          (plans.fetch(app).fetch(arm)[path] ||= {})[id] = "::KeystoneTrace#{i+1}"
        end
      end
      [top,plans]
    end

    def self.calls(document)
      pairs = document.flat_map do |file,row|
        (row["calls"] || []).map do |call|
          [[file,call["start"],call["end"],call["method_name"]],call["return_type"]]
        end
      end
      pairs.group_by(&:first).select { |_,v| v.one? }.transform_values { |v| v.first.last }
    end

    def self.reach(before,after)
      old = calls(before).select { |_,t| t=="untyped" }
      new_calls = calls(after)
      common = old.keys & new_calls.keys
      traces = common.filter_map { |key| new_calls[key] if new_calls[key].to_s.include?("KeystoneTrace") }
      {unknown: old.size,comparable: common.size,marked: traces.size,
       origins: traces.flat_map { |t| t.scan(/KeystoneTrace\d+/) }.uniq.size}
    end
  end
end
