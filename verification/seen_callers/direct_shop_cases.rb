# frozen_string_literal: true

# The forms of shop_cases.rb with no relay between: a call by a name that no
# text writes reaches the private `held_ck1` itself and hands it :odd. In the
# booted shop each form gives :odd, whatever switch is on. One shop a form
# (`ONLY` picks one, `NAMES=1` lists them). Run with bin/probe.
HELD = "def one = held_ck1(1)\n  attr_reader :kept\n\n  private\n\n  def held_ck1(item) = @kept = item\nend\n"
FORMS = {
  "a control" => { "app/models/ck1.rb" => "class Ck1\n  #{HELD}" },
  "an enumerator of a name in hand" => {
    "app/models/ck1.rb" => "class Ck1\n  #{HELD}",
    "app/models/crate.rb" => "class Crate\n  def go(held, name, memo) = held.enum_for(name, memo).first(1)\nend\n"
  },
  "a string compiled by the virtual machine" => {
    "app/models/ck1.rb" => "class Ck1\n  #{HELD}",
    "app/models/crate.rb" => "class Crate\n  def go(code) = RubyVM::InstructionSequence.compile(code).eval\nend\n"
  },
  "a controller's own name for send" => {
    "app/controllers/ck1.rb" => "class Ck1 < ActionController::Base\n  def go(name, memo)\n    send_action(name, memo)\n  rescue NoMethodError\n    nil\n  end\n\n  #{HELD}"
  }
}.freeze
KEY = '%w[held ck1].join("_").to_sym'
RUNS = {
  "a control" => "Ck1.new.tap(&:one)",
  "an enumerator of a name in hand" => "Ck1.new.tap { |x| Crate.new.go(x, #{KEY}, :odd) }",
  "a string compiled by the virtual machine" => "Ck1.new.tap { |x| $held = x; Crate.new.go(\"$held.send(:\#{#{KEY}}, :odd)\") }",
  "a controller's own name for send" => "Ck1.new.tap { |x| x.go(#{KEY}, :odd) }"
}.freeze
if ENV["NAMES"]
  puts FORMS.keys
  exit
end
ONLY = ENV.fetch("ONLY", FORMS.keys.first)
SHOP = { "write" => FORMS.fetch(ONLY) }.freeze
CASES = [[ONLY, nil, ONLY == FORMS.keys.first ? "1" : ":odd", "Ck1#held_ck1(item)"]].freeze
