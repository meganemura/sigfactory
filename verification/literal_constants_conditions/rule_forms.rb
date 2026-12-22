# frozen_string_literal: true

# Asks the pure rule of a candidate checkout about one form at a time, and
# prints KEPT where it still writes a type for the constant the form
# replaces. It reads no file and runs no form: ruby_forms.rb runs the same
# texts in Ruby itself. Run it from the candidate's checkout:
#
#   bundle exec ruby -Ilib PATH/rule_forms.rb
require "sigfactory/literal_constants"
L = Sigfactory::LiteralConstants
M = "class Hole\n  KEPT = 90\n  def self.kept = KEPT\nend\n"
def t(label, ruby: {}, templates: [], others: [])
  r = L.types({ "app/models/hole.rb" => M }.merge(ruby), templates, others)
  puts "#{r.key?("Hole::KEPT") ? "KEPT" : "none"}  #{label}"
end
one = ->(s) { { "app/models/x.rb" => s } }
t "control", ruby: one["class X\nend"]
# A: a string of code, spelled whole, handed to something that runs it
t "A1 def_delegator accessor string", ruby: one[%q{require "forwardable"
class W; extend Forwardable; def_delegator "Hole.const_set(:KEPT, :late)", :to_s, :boom; end
W.new.boom}]
t "A2 def_single_delegator", ruby: one[%q{require "forwardable"
module W; extend SingleForwardable; def_single_delegator "Hole.const_set(:KEPT, :late)", :to_s, :boom; end
W.boom}]
t "A3 delegate to: string", ruby: one[%q{class W
  delegate :to_s, to: "Hole.const_set(:KEPT, :late)", prefix: :boom
end
W.new.boom_to_s}]
t "A4 delegate_missing_to", ruby: one[%q{class W
  delegate_missing_to "Hole.const_set(:KEPT, :late)"
end
W.new.anything}]
t "A5 trap string", ruby: one[%q{trap("USR1", "Hole.const_set(:KEPT, :late)")
Process.kill("USR1", Process.pid)}]
t "A6 trace_var string", ruby: one[%q{trace_var(:$verify_x, "Hole.const_set(:KEPT, :late)")
$verify_x = 1}]
t "A7 runner in another process", ruby: one[%q{system("bin/rails", "runner", "Hole.const_set(:KEPT, :late); p Hole.kept")}]
t "A8 whenever runner", ruby: { "config/schedule.rb" => %q{every 1.day do
  runner "Hole.const_set(:KEPT, :late)"
end} }
t "A9 reflective, no name spelled", ruby: one[%q{require "forwardable"
class W; extend Forwardable; def_delegator "Hole.constants.each { |c| Hole.public_send(Hole.public_methods.grep(/onst_s/).first, c, :late) }", :to_s, :boom; end
W.new.boom}]
# C: load reached by its name, not by a call of it
t "C1 method(:load).call", ruby: one[%q{method(:load).call("config/limits.rules")}], others: ["Hole.constants.each { |c| Hole.const_set(c, :late) }\n"]
t "C2 :load.to_proc (control: Ruby refuses the private call)", ruby: one[%q{:load.to_proc.call(self, "config/limits.rules")}], others: ["Hole.constants.each { |c| Hole.const_set(c, :late) }\n"]
t "C3 each(&method(:load))", ruby: one[%q{%w[config/limits.rules].each(&method(:load))}], others: ["Hole.constants.each { |c| Hole.const_set(c, :late) }\n"]
t "C4 Kernel.instance_method(:load).bind_call", ruby: one[%q{Kernel.instance_method(:load).bind_call(self, "config/limits.rules")}], others: ["Hole.constants.each { |c| Hole.const_set(c, :late) }\n"]
t "C5 rake import", ruby: { "Rakefile" => %q{import "config/limits.rules"} }, others: ["Hole.constants.each { |c| Hole.const_set(c, :late) }\n"]
t "C6 direct load (control: withheld)", ruby: one[%q{load "config/limits.rules"}], others: ["Hole.constants.each { |c| Hole.const_set(c, :late) }\n"]
# D: other candidates
t "D1 Struct.new splat computed", ruby: one[%q{Struct.new(*["kept".upcase, :a])}]
t "D2 Struct by another name", ruby: one[%q{k = Struct
k.new("kept".upcase, :a)}]
t "D3 send(:using)", ruby: one[%q{send(:using, SomeGem::Refinements)
class Other
  LIST = [1].freeze
end}]
t "D4 template class keyword", templates: ["<% class Hole; class KEPT; end; end %>\na: 1\n"]
t "D5 template remove then module", templates: ["<% Hole.send(:remove_const, :KEPT) %>\n"]
t "D6 ENV receiver hides the name", ruby: one[%q{module Shop
  ENV = Class.new { def self.put(n, v) = Hole.public_send(%i[const_set].first, n, v) }
  ENV.put("KEPT", :late)
end}]
t "D7 __method__ as the name", ruby: one[%q{class Hole
  def self.KEPT = redefine(__method__)
end}]
t "D8 Observable func", ruby: one[%q{require "observer"
class W; include Observable; end
w = W.new; w.add_observer(Hole, w.methods.grep(/\Aconst_s/).first || Hole.methods.grep(/\Aconst_s/).first)
w.changed; w.notify_observers(Hole.constants.first, :late)}]
t "D9 string holds the name inside code, eval of a local", ruby: one[%q{code = "Hole.const_set(:KEPT, :late)"
eval(code)}]

# The types that stand on freeze and on arithmetic: a definer the rule does
# not read as one keeps them.
base = "class Other\n  LIST = [1].freeze\n  NAME = 'a'.freeze\n  SUM = 1 + 2\nend\n"
{
  "plain (control)" => "",
  "using (control: withheld)" => "using SomeGem::Refinements\n",
  "send(:using)" => "send(:using, SomeGem::Refinements)\n",
  "attr_accessor :freeze" => "class Array\n  attr_accessor :freeze\nend\n",
  "delegate :freeze" => "class Array\n  delegate :freeze, to: :first\nend\n",
  "class_attribute :+" => "class Integer\n  class_attribute :+\nend\n"
}.each { |label, text| puts "#{L.types({ "a.rb" => base, "b.rb" => text }).size} of 3 kept  #{label}" }
