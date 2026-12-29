# frozen_string_literal: true

require "json"
require "set"

def reports(file)
  files = JSON.parse(File.read(file)).fetch("files").select { _1["kind"] == "ruby" }
  raise "Empty set" if files.empty?
  files.to_h do |row|
    key = row.fetch("path").sub(%r{\Abadkeys/}, "viewprobe/")
    [key, row.fetch("diagnostics").map { |d| [key, *d["start"].values_at("line", "column"), d["code"], d["header"]] }]
  end
end

source = ARGV.shift
expected = JSON.parse(File.read(source)).map do |file, line, col|
  [file.sub(%r{\Abadkeys/}, "viewprobe/"), line, col, "Ruby::ArgumentTypeMismatch"]
end
raise "Missing or duplicate edits" if expected.empty? || expected.uniq != expected
base, *runs = ARGV.map { reports(_1) }
runs.each do |run|
  raise "File mismatch" unless base.keys.sort == run.keys.sort
  old, fresh = [base, run].map { _1.values.flatten(1).tally }
  plus = fresh.flat_map { |key, count| [key] * [count - old.fetch(key, 0), 0].max }
  removed = old.sum { |key, count| [count - fresh.fetch(key, 0), 0].max }
  exact = (plus.map { _1.take(4) } & expected).size
  p files: run.size, matched_changes: exact, other_new: plus.size - exact, removed: removed
end
