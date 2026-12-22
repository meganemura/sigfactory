# frozen_string_literal: true

# Runs each form of rule_forms.rb in a Ruby process of its own, after the
# class is defined, and prints what the reader of the constant gives then.
# A form is a hole only where rule_forms.rb says KEPT and this file shows a
# value that is no Integer. It needs no checkout:
#
#   ruby PATH/ruby_forms.rb
require "rbconfig"; require "tmpdir"
HOLE = "class Hole\n  KEPT = 90\n  def self.kept = KEPT\nend\n"
FORMS = {
  "control" => "1",
  "A1 def_delegator accessor string" => %q{require "forwardable"
class W; extend Forwardable; def_delegator "Hole.const_set(:KEPT, :late)", :to_s, :boom; end
W.new.boom},
  "A2 def_single_delegator" => %q{require "forwardable"
module W; extend SingleForwardable; def_single_delegator "Hole.const_set(:KEPT, :late)", :to_s, :boom; end
W.boom},
  "A5 trap string" => %q{trap("USR1", "Hole.const_set(:KEPT, :late)")
Process.kill("USR1", Process.pid); sleep 0.2},
  "A6 trace_var string" => %q{trace_var(:$verify_x, "Hole.const_set(:KEPT, :late)")
$verify_x = 1},
  "A9 reflective, no name spelled" => %q{require "forwardable"
class W; extend Forwardable; def_delegator "Hole.constants.each { |c| Hole.public_send(Hole.public_methods.grep(/onst_s/).first, c, :late) }", :to_s, :boom; end
W.new.boom},
  "C1 method(:load).call" => %q{method(:load).call("config/limits.rules")},
  "C2 :load.to_proc (control: Ruby refuses the private call)" => %q{:load.to_proc.call(self, "config/limits.rules")},
  "C3 each(&method(:load))" => %q{%w[config/limits.rules].each(&method(:load))},
  "C4 instance_method(:load).bind_call" => %q{Kernel.instance_method(:load).bind_call(self, "config/limits.rules")},
  "C5 rake import" => %q{require "rake"
Rake.application.init("rake", ["-f", "Rakefile", "-s"]); Rake.application.load_rakefile},
  "D3 send(:using) of a refinement" => %q{module R; refine(Array) { define_method(:freeze) { 7 } }; end
send(:using, R)
class Other; LIST = [1].freeze; end
Hole.const_set(:SEEN, Other::LIST)
class Hole; def self.kept = SEEN; end},
  "D8 Observable func" => %q{require "observer"
class W; include Observable; end
w = W.new; w.add_observer(Hole, Hole.methods.grep(/\Aconst_s/).first)
w.changed; w.notify_observers(Hole.constants.first, :late)},
}
FORMS.each do |label, text|
  Dir.mktmpdir do |dir|
    Dir.mkdir(File.join(dir, "config"))
    File.write(File.join(dir, "config/limits.rules"), "Hole.constants.each { |c| Hole.const_set(c, :late) }\n")
    File.write(File.join(dir, "Rakefile"), %q{import "config/limits.rules"} + "\n")
    File.write(File.join(dir, "main.rb"), HOLE + text + "\nputs \"=> \#{Hole.kept.inspect} (\#{Hole.kept.class})\"\n")
    out = IO.popen([RbConfig.ruby, "-W0", "main.rb", chdir: dir, err: [:child, :out]], &:read)
    puts "#{label}: #{out.lines.last.to_s.strip}"
  end
end

# Ruby reads a source file up to a NUL byte and runs what stands before it.
Dir.mktmpdir do |d|
  File.binwrite(File.join(d, "reset.rb"), "Plan.const_set(Plan.constants.first, 'x')\n\0\nraise 'not reached'\n")
  File.write(File.join(d, "main.rb"), "class Plan\n  LIMIT = 90\nend\nrequire_relative 'reset'\nputs \"a file with a NUL after its first line: => \#{Plan::LIMIT.inspect}\"\n")
  system(RbConfig.ruby, "-W0", "main.rb", chdir: d)
end

# Ruby has no limit on the size of a source file.
{
  "a Ruby file over 1 MB with a computed const_set" => "Plan.const_set(Plan.constants.first, 'x')\n",
  "a seed file over 1 MB that assigns" => "Plan::LIMIT = 'x'\n"
}.each do |label, code|
  Dir.mktmpdir do |d|
    File.write(File.join(d, "big.rb"), code + ("# padding\n" * 110_000))
    File.write(File.join(d, "main.rb"), "class Plan\n  LIMIT = 90\nend\nrequire_relative 'big'\nputs \"#{label}: => \#{Plan::LIMIT.inspect}\"\n")
    system(RbConfig.ruby, "-W0", "main.rb", chdir: d)
  end
end
