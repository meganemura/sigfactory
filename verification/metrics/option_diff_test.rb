# frozen_string_literal: true

require "json"
require "open3"
require "tempfile"

rows = lambda do |day|
  (0...24).map do |hour|
    t = Time.utc(2000, 1, day, hour)
    { label: t.strftime("%H:%M %Z"), value: t.strftime("%FT%TZ") }
  end
end
a = rows.call(1)
b = rows.call(2)
[[b, true], [a, false], [b.reverse, false], [[a.first] + b.drop(1), false]].each do |other, accept|
  Tempfile.create do |file|
    file.write(JSON.generate([a, other]))
    file.flush
    out, status = Open3.capture2e("bin/lean-run", "verification/lean/OptionDiff.lean",
                                 file.path, chdir: File.expand_path("../..", __dir__))
    raise out unless status.success? == accept && out.include?(accept ? "labels preserved" : "no disjoint-value witness")
  end
end
