# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "tmpdir"

root = File.expand_path("../..", __dir__)
abort "Do not accept architecture violations" unless Dir.glob("archspec_todo*", base: root).empty?
command = [Gem.bin_path("archspec", "archspec"), "check"]
abort "Architecture check failed" unless system(*command, chdir: root)

# Require each planted violation to be diagnosed at its own source location.
Dir.mktmpdir("architecture") do |dir|
  # Keep each control independent of the original contents and symlinks.
  FileUtils.cp(File.join(root, "Archspec.rb"), dir)
  FileUtils.mkdir_p(File.join(dir, "lib/sigfactory"))
  File.write(File.join(dir, "lib/sigfactory/workspace.rb"), "module Sigfactory; class Workspace; end; end\n")
  controls = {
    "lib/sigfactory/data_shapes.rb" => "Sigfactory::Workspace",
    "lib/sigfactory/data_shapes/shape.rb" => "Sigfactory::Workspace",
    "lib/sigfactory/booted/forms.rb" => "Steep::Project",
    "lib/sigfactory/booted/entities.rb" => "RBS::Parser"
  }
  expected = controls.map do |path, reference|
    file = File.join(dir, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.binwrite(file, "#{reference}\n")
    rule = path.include?("/booted/") ? "constants.forbid" : "dependencies.forbid"
    [path, 1, rule, reference]
  end
  output, status = Open3.capture2(*command, "--format", "json", chdir: dir)
  actual = JSON.parse(output).fetch("violations").map do |row|
    [*row.fetch_values("path", "line", "rule"), row.fetch("evidence").to_s.split.last]
  end
  abort output unless status.exitstatus == 1 && actual.sort == expected.sort
  puts "Detected all #{expected.size} planted violations."
end
