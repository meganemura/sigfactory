# frozen_string_literal: true

# A read of a `-> void` method through a name that is computed, or through an
# object that stands for the method: does a checker ever see the `void`? Each
# line reads the value and runs in Ruby. It is checked with the method written
# `untyped` and with `void`, on a receiver that has its type, and a line that
# `void` alone refuses is a false finding. The controls spell the name.
#
#   CHECKERS="scarp steep" ruby hidden_reads.rb FOLDER      in sigfactory's bundle
require "fileutils"
require "open3"
READS = {
  "control: a call" => "row.shown.upcase", "control: an argument" => "[row.shown].first.upcase", "control: a condition" => "row.shown ? 1 : 2", "control: &:shown" => "[row].map(&:shown).first.upcase", "control: then" => "row.then(&:shown).upcase",
  "send" => "row.send(name).upcase", "public_send" => "row.public_send(name).upcase", "__send__" => "row.__send__(name).upcase", "send, spelled" => "row.send(:shown).upcase", "public_send, spelled" => "row.public_send(:shown).upcase",
  "method" => "row.method(name).call.upcase", "method, spelled" => "row.method(:shown).call.upcase", "method, to_proc" => "[1].map { row.method(:shown).to_proc.call }.first.upcase", "public_method" => "row.public_method(name).call.upcase", "instance_method" => "Row.instance_method(name).bind_call(row).upcase", "bind" => "Row.instance_method(:shown).bind(row).call.upcase",
  "&name" => "[row].map(&name.to_sym).first.upcase", "to_proc" => "name.to_sym.to_proc.call(row).upcase", "instance_eval of a text" => "row.instance_eval(\"shown\").upcase", "eval" => "eval(\"row.shown\").upcase", "instance_eval, a block" => "row.instance_eval { shown }.upcase", "instance_exec, a block" => "row.instance_exec { shown }.upcase",
  "define_method" => "(Row.define_method(:told, Row.instance_method(:shown)); row.public_send(:told)).upcase", "enum_for" => "row.enum_for(name).size.nil?", "a proc" => "proc { |one| one.shown }.call(row).upcase", "a lambda" => "->(one) { one.shown }.call(row).upcase", "a condition of send" => "row.send(name) ? 1 : 2", "an argument of send" => "[row.send(name)].first.upcase", "an untyped receiver" => "any.shown.upcase", "an untyped receiver, a condition" => "any.shown ? 1 : 2"
}.freeze
root = File.expand_path(ARGV.fetch(0))
%w[lib sig].each { FileUtils.mkdir_p(File.join(root, _1)) }
code = "class Row\n  def shown = \"ab\"\nend\nclass Desk\n  def row = Row.new\n  def any = Row.new\n  def name = \"nwohs\".reverse\n#{READS.each_value.with_index.map { |text, i| "  def go_#{i}\n    #{text}\n  end\n" }.join}end\n"
eval(code) # rubocop:disable Security/Eval
READS.size.times { Desk.new.public_send("go_#{_1}") }
File.write(File.join(root, "lib/desk.rb"), code)
File.write(File.join(root, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\"; configure_code_diagnostics(Steep::Diagnostic::Ruby.default) }\n")
starts = code.lines.each_with_index.filter_map { |line, i| [i + 1, $1.to_i] if line =~ /def go_(\d+)/ }
ENV.fetch("CHECKERS", "scarp steep").split.each do |checker|
  said = %w[untyped void].to_h do |type|
    File.write(File.join(root, "sig/desk.rbs"), "class Row\n  def shown: () -> #{type}\nend\nclass Desk\n  def row: () -> Row\n  def any: () -> untyped\n  def name: () -> String\n#{READS.size.times.map { "  def go_#{_1}: () -> untyped\n" }.join}end\n")
    output, = Open3.capture2e("bundle", "exec", checker, "check", chdir: root)
    abort output if output !~ /problem|No type error/i
    [type, output.scan(%r{lib/desk\.rb:(\d+):\d+: \[\w+\] (.*)}).map { |line, words| [starts.reverse.find { _1.first <= line.to_i }.last, words] }]
  end
  puts checker
  READS.each_key.with_index { |name, i| words = (said["void"] - said["untyped"]).select { _1.first == i }.map(&:last); puts "  #{words.empty? ? "quiet  " : "refused"} #{name}#{": #{words.first}" unless words.empty?}" }
end
