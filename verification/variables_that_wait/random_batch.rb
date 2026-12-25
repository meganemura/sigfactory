# frozen_string_literal: true

# random_cases.rb with all classes in one plain project, for many seeds in little time. Each class has variables and methods of names of
# its own. Ruby runs each one first; a class of value that it saw in a variable and that the type leaves out is "WRONG".
#
#   SEED=1 COUNT=200 BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby random_batch.rb CHECKOUT
require "fileutils"
require "json"
require "open3"
require "tmpdir"
require_relative "random_cases"
SAID = { "Integer" => /::Integer\b/, "String" => /::String\b|"s"/, "Symbol" => /::Symbol\b|(?<!:):x\b/, "Float" => /::Float\b/, "NilClass" => /\bnil\b|\?/, "Array" => /::Array\b|\[/, "TrueClass" => /\bbool\b|\btrue\b/ }.freeze
sources = CASES.to_h { |title, source, _, _| [title.split.first, source] }
seen = CASES.group_by { _1.first.split.first }.transform_values { |rows| rows.map { _1.first.split.last } }
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "config")])
  File.write(File.join(dir, "probe.gemspec"), %(Gem::Specification.new { |s| s.name = "probe" }\n))
  File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
  File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
  sources.each { |name, text| File.write(File.join(dir, "lib/#{name.downcase}.rb"), text.gsub(/@([abc])\b/) { "@#{$1}_#{name.downcase}" }.gsub(/\b(seen|mid|deep)_([abc])\b/) { "#{$1}_#{$2}_#{name.downcase}" }.gsub(/\bkeep\b/, "keep_#{name.downcase}")) }
  out, status = Open3.capture2e({ "SIGFACTORY_CHECKER" => "scarp" }, "ruby", "-W0", "-I#{ARGV.fetch(0)}/lib", "#{ARGV.fetch(0)}/exe/sigfactory", "rbs", chdir: dir)
  abort out.lines.last(5).join unless status.success?
  types = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("variables").to_h { [_1["name"], _1["type"]] }
  count = Hash.new(0)
  sources.each_key do |name|
    type = types["@a_#{name.downcase}"]
    lost = type ? seen.fetch(name).reject { |klass| type.match?(SAID.fetch(klass)) || type == "top" } : []
    count[type.nil? ? "untyped" : lost.empty? ? "right" : "WRONG"] += 1
    puts "WRONG #{name}: #{type} leaves out #{lost.join(", ")}\n#{sources[name].lines.grep(/def w/).join}" unless lost.empty?
  end
  puts "seed #{ENV["SEED"]}: #{count.sort.map { _1.join(" ") }.join(", ")}"
end
