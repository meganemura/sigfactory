# frozen_string_literal: true

# Which calls reach an action, by the arguments: 14 lists of parameters
# against 20 lists of arguments. Ruby says whether the call runs the def, and
# the rule has to read the value of each one that does. A call that Ruby
# refuses may leave the action void.
#
#   SIGFACTORY=<checkout> bundle exec ruby argument_shapes.rb
$LOAD_PATH.unshift(File.join(ENV.fetch("SIGFACTORY"), "lib"))
require "sigfactory/void_results"
V = Sigfactory::VoidResults
TAKEN = ["", "(a)", "(a = 1)", "(*)", "(*a)", "(a:)", "(a: 1)", "(**a)", "(**nil)", "(...)", "(&run)", "(a, b = 1)", "(a, *b)", "(a, b: 1)"].freeze
GIVEN = ["", "(1)", "(1, 2)", "(a: 1)", "(b: 1)", "(**{})", "(**{ a: 1 })", "(*[])", "(*[1])", "(*[{ a: 1 }])", "(1, a: 1)", "(1, b: 1)", "(a: 1, **{})", "({ a: 1 })", "(\"a\" => 1)", "(1, **{})", "(&nil)", " { 1 }", "(a: 1) { 1 }", "(1, *[], b: 1)"].freeze
related = ->(one, other) { one == other && one == "::ShopsController" }
wrong = lost = runs = 0
TAKEN.each do |taken|
  GIVEN.each do |given|
    klass = Class.new { class_eval("def show#{taken} = 5") }
    reached = begin
      eval("klass.new.show#{given}") == 5 # rubocop:disable Security/Eval
    rescue ArgumentError
      false
    end
    text = "class ShopsController\n  def show#{taken}\n    tick\n  end\nend\nclass Look\n  def go(page) = page.show#{given}.to_s\nend\n"
    asked = V::Asked.new(owner: "::ShopsController", name: "show", singleton: false, places: [["a.rb", 2]], hidden: false, action: true, through: V::RUNS_ACTION, arounds: [])
    void = V.new({ "a.rb" => text }, {}, [], ->(name, above) { name == "::ShopsController" && above == V::ACTION }).dropped([asked], related).any?
    runs += 1 if reached
    (wrong += 1) && puts("MISS  def show#{taken}, page.show#{given}") if reached && void
    lost += 1 if !reached && !void
  end
end
puts "#{TAKEN.size * GIVEN.size} pairs, #{runs} run the action, #{wrong} of them void; #{lost} that Ruby refuses are read all the same"
