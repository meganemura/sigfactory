# frozen_string_literal: true

# The same in a booted app, where a method of Rails gets the block, or one of
# an object the checker does not know. The run-time value is that of the
# object that runs the block.
W = lambda { |n, body| ["app/services/w#{n}.rb", "class W#{n}\n  def zed = 1\n  def zod = \"a\"\n  def self.name = 1\n#{body.lines.map { "  #{_1}" }.join}end\n"] }
SHOP = { "write" => {
  "app/services/runner.rb" => "class Runner\n  def zed = :odd\n  def on(&run)\n    instance_exec(&run)\n    5\n  end\n  def fine\n    yield\n    5\n  end\nend\n",
}.merge(*[
  W.(1, "def get\n  x = 1\n  Runner.new.on { x = zed }\n  x\nend\n"),
  W.(2, "def get\n  Runner.new.on { return zed }\n  2\nend\n"),
  W.(3, "def get\n  x = 1\n  Runner.new.fine { x = zed }\n  x\nend\n"),
  W.(4, "def self.get\n  x = 1\n  ActiveSupport.on_load(:active_record) { x = name }\n  x\nend\n"),
  W.(5, "def self.get\n  ActiveSupport.on_load(:active_record) { return name }\n  1\nend\n"),
  W.(6, "def get\n  x = 1\n  Rails.application.configure { x = zed }\n  x\nend\n"),
  W.(7, "def get\n  Product.all.extending { return zed }\n  2\nend\n"),
  W.(8, "def self.get\n  Product.all.extending { return name }\n  2\nend\n"),
  W.(9, "def self.get\n  Class.new { return name }\n  2\nend\n"),
  W.(10, "def self.get(it)\n  it.on { return name }\n  2\nend\n"),
  W.(11, "def self.get(it)\n  x = 1\n  it.on { x = name }\n  x\nend\n"),
  W.(12, "def get(it)\n  it.on { @kept = zed }\n  2\nend\ndef kept = @kept\n"),
].map { |k, v| { k => v } }), "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [
  ["1 app runner, written", nil, ":odd", "W1#get"],
  ["2 app runner, returned", nil, ":odd", "W2#get"],
  ["4 on_load written", nil, "\"A\"", "W4.get"],
  ["5 on_load returned", nil, "\"A\"", "W5.get"],
  ["6 configure written", nil, ":odd", "W6#get"],
  ["7 extending, instance", nil, "\"A\"", "W7#get"],
  ["8 extending returned", nil, "\"A\"", "W8.get"],
  ["9 Class.new returned", nil, "nil", "W9.get"],
  ["10 untyped receiver returned", nil, "\"A\"", "W10.get"],
  ["11 untyped receiver written", nil, "\"A\"", "W11.get"],
  ["12 ivar", nil, "nil", "W12#kept"],
].freeze
