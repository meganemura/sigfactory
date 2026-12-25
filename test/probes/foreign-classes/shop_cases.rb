# `new` on a constant that no class of the app has says nothing of the app's
# `initialize`, unless some code gives a class of the app that name by a string.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/zmine.rb" => "class Zmine\n  def initialize(name)\n    @name = name\n  end\nend\n",
    "app/models/zpair.rb" => "class Zpair\n  def initialize(name, size)\n    @name = name\n    @size = size\n  end\nend\n",
    "app/models/zold.rb" => <<~RUBY,
      module Zold
        include ActiveSupport::Deprecation::DeprecatedConstantAccessor
        deprecate_constant "Runner", "::Zmine", deprecator: ActiveSupport::Deprecation.new("1", "shop")
      end
    RUBY
    "app/models/zmaker.rb" => "class Zmaker\n  def one = Zmine.new(\"a\")\n  def old = Zold::Runner.new(5)\n  def pair = Zpair.new(\"a\", 1)\nend\n",
    "lib/tasks/zprint.rake" => "task(:zprint) { Zfar::Printer.new(5, \"b\").run }\n"
  }
}.freeze
CASES = [
  ["a constant that deprecate_constant answers", nil, "5", "Zmine#initialize(name)"],
  ["control: a library's class in a task", nil, "\"a\"", "Zpair#initialize(name)"]
].freeze
