# frozen_string_literal: true

require "json"
require "set"

module SetupReport
  module_function

  def calls(files)
    files.flat_map do |f|
      f.fetch("calls", []).map do |call|
        [[f.fetch("path"), *call.values_at("start", "end", "method_name")], call]
      end
    end.group_by(&:first).transform_values { _1.map(&:last) }
  end

  def diagnostics(files)
    files.flat_map do |f|
      f.fetch("diagnostics", []).map { [f.fetch("path"), *_1.values_at("start", "end", "code", "header", "message")] }
    end.tally
  end

  def compare(original, control, proposed)
    paths = [original, control, proposed].map { |rows| rows.map { _1.fetch("path") }.sort }
    raise "Different populations" unless paths.uniq.one? && paths.first.uniq == paths.first
    raise "Control drift" unless diagnostics(original) == diagnostics(control)
    left, right = [control, proposed].map { calls(_1) }
    raise "Different expressions" unless left.keys.to_set == right.keys.to_set
    changes = []
    left.each do |key, rows|
      old, fresh = rows.first, right.fetch(key).first
      raise "Ambiguous call" unless rows.one? && right[key].one?
      next if old.values_at("kind", "return_type") == fresh.values_at("kind", "return_type")
      changes << { key: key, from: old["kind"], to: fresh["kind"], result: fresh["return_type"] }
    end
    before, after = [control, proposed].map { diagnostics(_1) }
    added = (after.keys | before.keys).flat_map { |key| [key] * [after.fetch(key, 0) - before.fetch(key, 0), 0].max }
    removed = (before.keys | after.keys).flat_map { |key| [key] * [before.fetch(key, 0) - after.fetch(key, 0), 0].max }
    { changes: changes, added: added, removed: removed, paired: left.size }
  end
end

if $PROGRAM_NAME == __FILE__
  output = ARGV.pop
  summary = SetupReport.compare(*ARGV.map { JSON.parse(File.read(_1)).fetch("files") })
  p paired: summary[:paired], added: summary[:added].size, removed: summary[:removed].size
  p summary[:changes].map { _1.values_at(:from, :to) }.tally
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) { _1.puts JSON.generate(summary) }
end
