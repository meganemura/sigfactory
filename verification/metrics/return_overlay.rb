# frozen_string_literal: true

# Research only. Change one generated return in isolation and replay the checker.
require "json"
require "digest"
require "set"
require "tmpdir"
require "open3"
require "fileutils"

def replay(dir)
  out = File.join(dir, "result.json")
  FileUtils.rm_f(out)
  _, err, status = Open3.capture3("scarp", "check", "--format=json", "--calls", "--results",
                                  "--output=#{out}", chdir: dir)
  raise err unless [0, 1].include?(status.exitstatus)
  calls = {}
  health = {}
  JSON.parse(File.read(out)).fetch("files").each do |file|
    path = file.fetch("path")
    next unless path.start_with?("app/", "lib/")
    raise "duplicate path" if health.key?(path)
    health[path] = file.values_at("status", "unchecked", "diagnostics")
    file.fetch("calls").each do |call|
      key = [path, *call.values_at("start", "end", "node", "method_name")]
      raise "duplicate call" if calls.key?(key)
      calls[key] = call.values_at("receiver_type", "kind", "return_type")
    end
  end
  raise "empty" if calls.empty?
  [calls, health, status.exitstatus]
end

root, relative, old, replacement = ARGV
raise unless old.end_with?(" -> untyped") && replacement.match?(/\A::\w+\??\z/)
Dir.mktmpdir do |dir|
  %w[app lib sig Steepfile].each do |name|
    FileUtils.cp_r(File.join(root, name), dir)
  end
  path = File.realpath(relative, dir)
  raise unless path.start_with?(File.realpath(dir) + "/sig/sigfactory/") && path.end_with?(".rbs")
  lines = File.readlines(path)
  indices = lines.each_index.select { |i| lines[i].strip == old }
  raise "expected one signature" unless indices.one?
  digest = Digest::SHA256.file(path).hexdigest
  before, health, code = replay(dir)
  lines[indices.first].sub!(/untyped$/, replacement)
  File.write(path, lines.join)
  after, updated, exit_code = replay(dir)
  raise "site drift" unless before.keys.to_set == after.keys.to_set && health.keys.to_set == updated.keys.to_set
  changes = before.keys.select { |key| before[key] != after[key] }
  puts JSON.pretty_generate(signature_sha256: digest, sites: before.size, exits: [code, exit_code],
                            changed_files_health: health.count { |k, v| updated[k] != v },
                            receiver_transitions: changes.map { |k| [before[k][0], after[k][0]].map { |t| t == "untyped" ? "untyped" : "other" }.join(" -> ") }.tally,
                            kind_transitions: changes.map { |k| [before[k][1], after[k][1]].join(" -> ") }.tally)
end
