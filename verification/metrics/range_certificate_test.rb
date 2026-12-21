# frozen_string_literal: true

require "json"
require "open3"
require "tempfile"

root = File.expand_path("../..", __dir__)
run = lambda do |e|
  Tempfile.create do |file|
    file.write(JSON.generate(e))
    file.flush
    out, status = Open3.capture2e("bin/lean-run", "verification/lean/RangeCertificate.lean",
                                 file.path, "24", chdir: root)
    status.success? ? out.include?("observed range accepted") : (out.include?("rejected") ? false : raise(out))
  end
end

sample = JSON.parse(File.read(File.join(__dir__, "range_observed.json")))
raise unless run.call(sample)
[
  { "returned" => sample.fetch("returned").reverse },
  { "returned" => sample.fetch("returned")[0...-1] + [99] },
  { "yields" => sample.fetch("yields").drop(1) },
  { "times" => [] },
  { "hours" => sample.fetch("hours").reverse },
  { "resultType" => "::Array[untyped]" }
].each do |change|
  raise "accepted corrupted evidence" if run.call(sample.merge(change))
end
