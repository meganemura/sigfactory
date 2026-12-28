# frozen_string_literal: true

require "fileutils"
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
  locations = controls.map do |path, reference|
    file = File.join(dir, path)
    File.open(file, "a") { |io| io.puts reference }
    "#{path}:#{File.foreach(file).count}:"
  end
  output, status = Open3.capture2e(*command, chdir: dir)
  abort output unless status.exitstatus == 1 && locations.all? { |where| output.include?(where) }
  puts "Detected all #{locations.size} planted violations."
end
