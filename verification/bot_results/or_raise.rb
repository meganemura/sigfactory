# frozen_string_literal: true

# A local after `name ||= value`, where the value never comes: `raise`, `fail`,
# or a method written `-> bot`. Every method runs to its end in Ruby and calls
# `upcase` on a String. A line that a checker refuses is a false finding.
#
#   CHECKERS="scarp steep" ruby or_raise.rb FOLDER      in sigfactory's bundle
require "fileutils"
require "open3"
BODIES = {
  "a local" => "name = maybe\nname ||= raise(\"x\")\nname.upcase",
  "a local, by fail" => "name = maybe\nname ||= fail(\"x\")\nname.upcase",
  "a local, by a method written bot" => "name = maybe\nname ||= stop!\nname.upcase",
  "a local, by a begin" => "name = maybe\nname ||= begin\n  raise \"x\"\nend\nname.upcase",
  "a parameter" => ["(name = \"ab\")", "name ||= raise(\"x\")\nname.upcase"],
  "a keyword" => ["(name: \"ab\")", "name ||= raise(\"x\")\nname.upcase"],
  "the value of the write" => "name = maybe\nother = (name ||= raise(\"x\"))\nother.upcase",
  "an instance variable" => "@name = maybe\n@name ||= raise(\"x\")\n@name.upcase",
  "written out" => "name = maybe\nname = name || raise(\"x\")\nname.upcase",
  "a guard" => "name = maybe\nraise(\"x\") unless name\nname.upcase",
  "another value" => "name = maybe\nname ||= \"cd\"\nname.upcase"
}.freeze
root = File.expand_path(ARGV.fetch(0))
%w[lib sig].each { FileUtils.mkdir_p(File.join(root, _1)) }
code = +"class Desk\n  def maybe = \"ab\"\n  def stop! = raise(\"x\")\n"
BODIES.each_value.with_index do |(first, second), i|
  code << "  def go_#{i}#{first if second}\n#{(second || first).gsub(/^/, "    ")}\n  end\n"
end
code << "end\n"
kinds = BODIES.values.map { |first, second| second ? (first.include?(":") ? "(?name: String?)" : "(?String?)") : "()" }
File.write(File.join(root, "lib/desk.rb"), code)
File.write(File.join(root, "sig/desk.rbs"), "class Desk\n  @name: String?\n  def maybe: () -> String?\n  def stop!: () -> bot\n#{kinds.each_with_index.map { |kind, i| "  def go_#{i}: #{kind} -> String\n" }.join}end\n")
File.write(File.join(root, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\" }\n")
eval(code) # rubocop:disable Security/Eval
BODIES.each_key.with_index { |name, i| abort "#{name} does not run" unless Desk.new.public_send("go_#{i}").is_a?(String) }
starts = code.lines.each_with_index.filter_map { |line, i| [i + 1, $1.to_i] if line =~ /def go_(\d+)/ }
ENV.fetch("CHECKERS", "scarp steep").split.each do |checker|
  output, = Open3.capture2e("bundle", "exec", checker, "check", chdir: root)
  abort output if output !~ /problem|No type error/i
  said = output.scan(%r{lib/desk\.rb:(\d+):\d+: \[\w+\] (.*)}).to_h { |line, words| [starts.reverse.find { _1.first <= line.to_i }.last, words] }
  puts "#{checker}: #{said.size} of #{BODIES.size} refused"
  BODIES.each_key.with_index { |name, i| puts "  #{said.key?(i) ? "refused" : "ok     "}  #{name}#{": #{said[i]}" if said.key?(i)}" }
end
