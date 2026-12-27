# frozen_string_literal: true

# Use the original five review buckets even when shipped signatures change.
require "json"
groups = JSON.parse(File.read(File.join(__dir__, "groups.json")))
abort "Missing review buckets" unless groups.size == 1009

def summarize(files,groups)
  counts = Hash.new(0)
  pairs = Hash.new { |h,k| h[k]=Hash.new(0) }
  stats = Hash.new(0)
  files.each do |f|
    stats["files:#{f["status"]}"]+=1
    Array(f["calls"]).each do |call|
      next if call["built"]
      stats["sites"] += 1
      names=Array(call["method_decls"]).map { |x| x.delete_prefix("::").sub(".", "::<<self#") }.uniq
      matched=names.select { |x| groups.key?(x) }
      if names.empty?
        stats["no declaration"] += 1
      elsif matched.empty?
        stats["no match"] += 1
      elsif names.size>1
        stats["ambiguous"] += 1
      else
        k=matched.first
        stats["unique"] += 1
        counts[groups.fetch(k)] += 1
        shape = call["kind"] != "typed" ? "unchecked" : call["return_type"] == "untyped" ? "untyped" : "other"
        pairs[k][shape]+=1
      end
    end
  end
  raise unless counts.values.sum == stats["unique"]
  {stats:, counts:, pairs: pairs.sort.to_h}
end

require "sigfactory"
cli=Sigfactory::CLI.new(stdout: $stderr)
facts=cli.instance_variable_get(:@workspace).facts or abort "No saved facts"
project=cli.send(:open_project)
cli.send(:read_as,project,facts)
declared=cli.send(:declarations,project)
facts=cli.instance_variable_get(:@workspace).with_checked(facts,project.checked_files,declared)
sources=cli.send(:outlines,project,facts)
workspace=cli.instance_variable_get(:@workspace)
decisions=facts.infer_types ? workspace.kept_decisions(project,facts) : Sigfactory::Results::NONE
abort "No matching decisions" unless decisions
cli.send(:prepare_calls,project,facts,declared,sources,decisions)
files = project.call_files(project.checked_files)
abort "No calls" if files.empty? || files.none? { |f| f.fetch("status")=="typed" }
abort "Missing call data" unless files.all? { |file| file["status"] == "typed" && file["calls"] }
summary = summarize(files, groups)
# Keep method-level counts private. Never emit paths, positions or examples.
puts JSON.generate(summary)
