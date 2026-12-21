# frozen_string_literal: true

require_relative "shape_binding"
require "fileutils"
require "tmpdir"

# Single synthetic path. Intern full source and dependency version by
# exact equality across both snapshots. No hash digest or line-only hit.
ids = {}
rows = lambda do |text, version|
  raise unless Prism.parse(text).success?
  matches = ShapeBinding.scan(text)
  next [[], []] unless matches.size == 1
  name, defs, calls = matches.first
  [defs, calls].map do |nodes|
    nodes.map do |n|
      loc = n.location
      dep = [text, version, name, loc.start_offset, loc.end_offset]
      "(#{loc.start_line},#{ids[dep] ||= ids.size})"
    end
  end
end

src = "def a; params.require(:item).permit(:x); end"
other = "def b; unknown; end"
double = "def a; other.require(:k); params.require(:item).permit(:x); end"
raise unless ShapeBinding.scan(double).first.last.size == 2
raise if ShapeBinding.scan("def a;")
lines = ["import EvidenceBinding", "open Sigfactory.EvidenceBinding"]
[
  [src, src, 0, true],
  [src, "#{src}; #{other}", 0, false],
  ["#{other}; #{src}", src, 0, false],
  ["#{src}; #{other}", "#{src}; #{other}", 0, false],
  [double, double, 0, false],
  [src, src.sub(":x", ":y"), 0, false],
  [src, src, 1, false],
  [src, other, 0, false]
].each do |old, current, version, expected|
  before = rows.call(old, 0)
  after = rows.call(current, version)
  checks = before.zip(after).map { |a, b| "reuse [#{a.join(',')}] [#{b.join(',')}] 1" }
  lines << "#guard (#{checks.join(' && ')}) == #{expected}"
end
Dir.mktmpdir do |dir|
  FileUtils.cp(File.expand_path("../lean/EvidenceBinding.lean", __dir__), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Eight paired definition and call checks passed"
