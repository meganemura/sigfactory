# frozen_string_literal: true

# Right code that keeps `self` in a local and reads it in a block with
# another self. Ruby runs each line, and each line that a checker reports is
# a false finding.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby right_code.rb FOLDER
require "fileutils"
require "open3"

LINES = [
  "Other.new.instance_eval { me.zed }", "Other.new.instance_exec(1) { |_| me.zed }", "Other.class_eval { me.zed }", "Other.class_exec { me.zed }",
  "Other.define_method(:a) { me.zed }", "Other.new.define_singleton_method(:b) { me.zed }.then { 1 }", "Class.new { me.zed }", "Class.new(Other) { define_method(:c) { me.zed } }",
  "Module.new { me.zed }", "Struct.new(:a) { me.zed }", "Data.define(:a) { me.zed }", "Other.singleton_class.instance_eval { me.zed }", "Object.new.instance_eval { me.zed }",
  # The same self, for comparison.
  "[1].each { me.zed }", "me.instance_eval { me.zed }", "Thread.new { me.zed }.join",
].freeze

folder = File.expand_path(ARGV.fetch(0))
raise "#{folder} is there" if File.exist?(folder)

FileUtils.mkdir_p(%w[lib sig].map { File.join(folder, _1) })
body = ->(name) { "  def #{name}\n    me = self\n#{LINES.map { "    #{_1}\n" }.join}  end\n" }
File.write(File.join(folder, "lib/a.rb"), "class Q\n  def zed = 1\n  def self.zed = 1\n#{body.("go")}#{body.("self.go")}end\nclass Other\nend\n")
File.write(File.join(folder, "sig/a.rbs"), "class Other\nend\nclass Q\n  def zed: () -> Integer\n  def self.zed: () -> Integer\n  def go: () -> untyped\n  def self.go: () -> untyped\nend\n")
File.write(File.join(folder, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\" }\n")
load File.join(folder, "lib/a.rb")
Q.new.go
Q.go
text = File.readlines(File.join(folder, "lib/a.rb"), chomp: true)
%w[steep scarp].each do |checker|
  said, = Open3.capture2e("bundle", "exec", checker, "check", chdir: folder)
  found = said.scan(/^lib\/a\.rb:(\d+):\d+: \[\w+\] (.*)$/)
  puts "== #{checker}: #{found.size} false of #{LINES.size * 2}", found.map { |line, message| "#{text[line.to_i - 1].strip.ljust(66)} #{message}" }
end
