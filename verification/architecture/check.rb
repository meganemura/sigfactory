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
  FileUtils.cp_r([File.join(root, "lib"), File.join(root, "Archspec.rb")], dir)
  controls = {
    "lib/sigfactory/data_shapes.rb" => "Sigfactory::Workspace",
    "lib/sigfactory/data_shapes/shape.rb" => "Sigfactory::Workspace",
    "lib/sigfactory/booted/forms.rb" => "Steep::Project",
    "lib/sigfactory/booted/entities.rb" => "RBS::Parser"
  }
  expected = controls.map do |path, reference|
    file = File.join(dir, path)
    # The clean scan above checked the original contents. Use these exact
    # paths, but do not append to comments, data sections or magic headers.
    abort "Missing control source #{path}" unless File.file?(file)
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
