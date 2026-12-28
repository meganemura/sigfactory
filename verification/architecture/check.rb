# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "tmpdir"
require_relative "loads"

root = File.expand_path("../..", __dir__)
LoadBoundaries.check(root)
abort "Do not accept architecture violations" unless Dir.glob("archspec_todo*", base: root).empty?
command = [Gem.bin_path("archspec", "archspec"), "check"]
abort "Architecture check failed" unless system(*command, chdir: root)

# Require each planted violation to be diagnosed at its own source location.
Dir.mktmpdir("architecture") do |dir|
  # Keep each control independent of the original contents and symlinks.
  FileUtils.cp(File.join(root, "Archspec.rb"), dir)
  FileUtils.mkdir_p(File.join(dir, "lib/sigfactory"))
  File.write(File.join(dir, "lib/sigfactory/workspace.rb"), "module Sigfactory; class Workspace; end; end\n")
  FileUtils.mkdir_p(File.join(dir, "lean_to_ruby"))
  File.write(File.join(dir, "lean_to_ruby/graph.rb"), "module LeanToRuby; class Graph; end; end\n")
  controls = [
    ["lean_to_ruby/generate.rb", "Sigfactory::Workspace"],
    ["lib/sigfactory/trees.rb", "LeanToRuby::Graph"],
    ["lib/sigfactory/project.rb", "SigfactoryDerivedCore::Program"],
    ["lib/sigfactory/core/derived.rb", "Sigfactory::Workspace"],
    ["lib/sigfactory/core/derived.rb", "Prism::Node"],
    ["lib/sigfactory/core/derived.rb", "Steep::Project"],
    ["lib/sigfactory/core/derived.rb", "RBS::Parser"],
    ["lib/sigfactory/core/derived.rb", "LeanToRuby::Graph"],
    ["lib/sigfactory/data_shapes.rb", "Sigfactory::Workspace"],
    ["lib/sigfactory/data_shapes/shape.rb", "Sigfactory::Workspace"],
    ["lib/sigfactory/booted/forms.rb", "Steep::Project"],
    ["lib/sigfactory/booted/entities.rb", "RBS::Parser"]
  ]
  expected = controls.group_by(&:first).flat_map do |path, probes|
    file = File.join(dir, path)
    FileUtils.mkdir_p(File.dirname(file))
    # Keep the generated dependency target for the consumer control.
    lines = path.end_with?("/derived.rb") ? ["module SigfactoryDerivedCore; class Program; end; end"] : []
    rows = probes.map do |_, reference|
      lines << reference
      rule = case path
             when "lib/sigfactory/project.rb" then "dependencies.consumers"
             when "lib/sigfactory/trees.rb", %r{/data_shapes[/.]} then "dependencies.forbid"
             else "constants.forbid"
             end
      [path, lines.size, rule, reference]
    end
    File.binwrite(file, lines.join("\n") + "\n")
    rows
  end
  output, status = Open3.capture2(*command, "--format", "json", chdir: dir)
  actual = JSON.parse(output).fetch("violations").map do |row|
    [*row.fetch_values("path", "line", "rule"), row.fetch("evidence").to_s.split.last]
  end
  abort output unless status.exitstatus == 1 && actual.sort == expected.sort
  puts "Detected all #{expected.size} planted violations."
end
