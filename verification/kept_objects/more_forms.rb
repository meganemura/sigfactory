# frozen_string_literal: true

# A public method of a class whose objects the app keeps: every call in sight passes an Integer. Each form passes a String in a way of its own, and `zq` runs it.
box = "class Zbox\n  attr_accessor :zv\n  def zput(v) = @zlast = v\n  def zlast = @zlast\n  def each = yield(\"s\")\n  include Enumerable\nend\n"
one = ->(name, body, more = {}, extra = "") { [name, { "app/services/zbox.rb" => box, "app/services/qq.rb" => "class Qq\n  def zone = Zbox.new.tap { _1.zput(1) }.zlast\n  def zq\n    b = Zbox.new\n    #{body}\n    b.zlast\n  end\n#{extra}end\n" }.merge(more), "Qq"] }
[
  one["control", "b.zput(2)"],
  one["each_entry of a method", "[\"s\"].each(&b.method(:zput))"],
  one["a name of a hash", "{ zput: \"s\" }.each { |m, v| b.public_send(m, v) }"],
  one["a name and a prefix", "b.public_send(\"z\" + \"put\", \"s\")"],
  one["try", "b.try(:zput, \"s\")"],
  one["with_options", "b.then { |x| x&.zput(\"s\") }"],
  one["a delegate", "Zfront.new(b).zput(\"s\")", { "app/services/zfront.rb" => "class Zfront\n  delegate :zput, to: :@b\n  def initialize(b) = @b = b\nend\n" }],
  one["a delegator", "SimpleDelegator.new(b).zput(\"s\")"],
  one["a copy", "b = b.dup.tap { _1.zput(\"s\") }"],
  one["a class below", "b = Zlow.new.tap { _1.zgo }", { "app/services/zlow.rb" => "class Zlow < Zbox\n  def zgo = zput(\"s\")\nend\n" }],
  one["a module's call on self", "b.extend(Zmix).zgo", { "app/services/zmix.rb" => "module Zmix\n  def zgo = zput(\"s\")\nend\n" }],
  one["instance_exec", "b.instance_exec(\"s\") { |v| zput(v) }"],
  one["a view", "ApplicationController.renderer.render(inline: \"<% @b.zput('s') %>\", assigns: { b: b })"],
  one["an initializer", "ZHAND.call(b)", { "config/initializers/zhand.rb" => "ZHAND = ->(b) { b.zput(\"s\") }\n" }],
  one["an alias in an initializer", "b.zother(\"s\")", { "config/initializers/zhand.rb" => "Rails.application.config.to_prepare { Zbox.alias_method(:zother, :zput) }\n" }],
  one["a task in lib", "load(Rails.root.join(\"lib/zrun.rb\").to_s); zrun(b)", { "lib/zrun.rb" => "def zrun(b) = b.zput(\"s\")\n" }],
  one["inject", "[b, \"s\"].inject(:zput)"],
  one["a notification", "ActiveSupport::Notifications.subscribed(->(*, p) { p[:b].zput(\"s\") }, \"z\") { ActiveSupport::Notifications.instrument(\"z\", b: b) }"],
  one["YAML", "b = YAML.unsafe_load(YAML.dump(b.tap { _1.zput(1) }).sub(\"zlast: 1\", \"zlast: s\"))"],
  one["a curried proc", "b.method(:zput).curry.call(\"s\")"],
  one["an enumerator", "[\"s\"].each_with_object(b) { |v, o| o.zput(v) }"]
]
