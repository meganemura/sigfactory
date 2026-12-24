# frozen_string_literal: true

# Variables that a `setup`, `teardown`, or `test` block writes, where another
# class or another object gets the write. One form a shop (ONLY=name), since
# a form that is held takes the types of its neighbours too.
BASE = "class BaseTest < ActiveSupport::TestCase\n  def self.fill = setup { @one = \"s\" }\nend\n"
test = lambda do |body, base: nil, extra: {}|
  above = base ? "BaseTest" : "ActiveSupport::TestCase"
  { "test/support/base_writes.rb" => base.to_s,
    "test/models/kept_test.rb" => "require \"test_helper\"\nrequire \"support/base_writes\"\nclass KeptTest < #{above}\n  setup { @one = 1 }\n  #{body}\n  def one = @one\nend\n" }.merge(extra)
end
box = lambda do |body|
  test.call("setup { #{body} }", extra: { "app/models/kept_box.rb" => "class KeptBox\n  def initialize = @held = 1\n  def held = @held\nend\n" })
end
# The test alone writes 1, so any other test reads what the class above wrote.
once = lambda do |owner, write = "setup { @one = \"s\" }"|
  above = owner == "Other" ? "class Other < ActiveSupport::TestCase" : "class #{owner}"
  { "test/support/base_writes.rb" => "#{above}\n  #{write}\nend\n",
    "test/models/kept_test.rb" => "require \"test_helper\"\nrequire \"support/base_writes\"\nclass KeptTest < ActiveSupport::TestCase\n  test(\"any\") { @one = 1 }\n  test(\"other\") { puts one.inspect }\n  def one = @one\nend\n" }
end
FORMS = {
  "right, one write" => [test.call(""), "1", "KeptTest#one"],
  "right, a box alone" => [box.call("KeptBox.new"), "1", "KeptBox#held"],
  "a setup in the reopened base" => [test.call("", extra: { "test/support/base_writes.rb" => "class ActiveSupport::TestCase\n  setup { @one = \"s\" }\nend\n" }), '"s"', "KeptTest#one"],
  "right, in a test alone" => [once.call("Other"), "nil", "KeptTest#one"],
  "a setup in the reopened base, a test beside it" => [once.call("ActiveSupport::TestCase"), '"s"', "KeptTest#one"],
  "a setup in the base in its module" => [once.call("ActiveSupport::TestCase").merge("test/support/base_writes.rb" => "module ActiveSupport\n  class TestCase\n    setup { @one = \"s\" }\n  end\nend\n"), '"s"', "KeptTest#one"],
  "a def of the reopened base" => [once.call("ActiveSupport::TestCase", "def setup = @one = \"s\""), '"s"', "KeptTest#one"],
  "a setup called on the base" => [test.call("", extra: { "test/support/base_writes.rb" => "ActiveSupport::TestCase.setup { @one = \"s\" }\n" }), '"s"', "KeptTest#one"],
  "a setup called on the class" => [test.call("", extra: { "test/models/late_test.rb" => "require \"models/kept_test\"\nKeptTest.setup { @one = \"s\" }\n" }), '"s"', "KeptTest#one"],
  "a setup in a macro of the class above" => [test.call("fill", base: BASE), '"s"', "KeptTest#one"],
  "a name in parts in a macro" => [test.call("spelled \"o\" \"ne\"", base: BASE.sub("def self.fill = setup { @one = \"s\" }", "def self.spelled(name) = setup { instance_variable_set(\"@\#{name}\", \"s\") }")), '"s"', "KeptTest#one"],
  "a setup of the class's own" => [test.call("setup { @one = \"s\" }", base: BASE.sub("fill = setup { @one = \"s\" }", "setup(&block) = Array.class_eval(&block)")), "1", "KeptTest#one"],
  "a write of another test" => [test.call("test(\"any\") { @one &&= :op }"), ":op", "KeptTest#one"],
  "a nested list of targets" => [test.call("setup { @many, (@one, *@rest) = 1, [2.5, :c] }"), "2.5", "KeptTest#one"],
  "a rescue" => [test.call("setup { begin; raise \"a\"; rescue => @one; end }"), "RuntimeError.new", "KeptTest#one"],
  "a for" => [test.call("setup { for @one in [:a] do end }"), ":a", "KeptTest#one"],
  "instance_eval on another object" => [box.call("KeptBox.new.instance_eval { @held = \"s\" }"), '"s"', "KeptBox#held"],
  "a method that the block defines" => [box.call("KeptBox.define_method(:fill) { @held = \"s\" }"), '"s"', "KeptBox#held"],
  "a block in a block of an object" => [box.call("KeptBox.new.tap { |box| box.instance_eval { [1].each { @held = \"s\" } } }"), '"s"', "KeptBox#held"]
}.freeze
only = ENV.fetch("ONLY")
SHOP = { "config" => ["Sigfactory.check_tests = true"], "write" => FORMS.fetch(only).first }.freeze
CASES = [[only, nil, *FORMS.fetch(only).drop(1)]].freeze
puts FORMS.keys if ENV["NAMES"]
