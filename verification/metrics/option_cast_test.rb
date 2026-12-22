# frozen_string_literal: true

require "open3"
require "tempfile"
require "json"

rows = (0...24).map do |hour|
  old, shifted = [1, 2].map { |day| Time.utc(2000, 1, day, hour) }
  label = old.strftime("%H:%M UTC")
  sql = old.strftime("%T")
  { oldLabel: label, newLabel: label, oldValue: old.to_s, newValue: shifted.to_s,
    oldSelected: [old.to_s], newSelected: [], oldCast: old.to_s, newCast: old.to_s,
    oldSql: sql, newSql: sql }
end
[{}, { newSelected: ["x"] }, { newCast: "x" }, { newSql: "x" }].each do |change|
  Tempfile.create do |file|
    file.write(JSON.generate([rows.first.merge(change)] + rows.drop(1)))
    file.flush
    out, status = Open3.capture2e("bin/lean-run", "verification/lean/OptionCast.lean", file.path,
                                 chdir: File.expand_path("../..", __dir__))
    expected = change.empty? ? "same choice preserved 24, conditional fallback changed 23" : "rejected comparison"
    raise out unless status.success? == change.empty? && out.include?(expected)
  end
end
