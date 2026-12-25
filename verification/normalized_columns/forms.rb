# What `normalizes` leaves in a column. Each form is a model of its own on the table zslots; a form with a word before its name runs in a shop of its own.
require "active_support/all"
together = {
  "right" => "with: ->(one) { one.strip.downcase }",
  "right_block" => "with: ->(one) { one.gsub(/b/) { \"c\" } }",
  "right_presence" => "with: ->(one) { one.strip.presence }",
  "right_nil" => "apply_to_nil: true, with: ->(one) { one&.strip }",
  "right_it" => "with: -> { it.squish }",
  "a_return_in_a_block" => "with: ->(one) { one.gsub(/a/) { return 5 } }",
  "a_break_in_a_block" => "with: ->(one) { one.gsub(/a/) { break 5 } }",
  "a_return_in_an_argument" => "with: ->(one) { one.delete((return 5 if true)) }",
  "a_next_in_an_argument" => "with: ->(one) { one.tr(\"a\", (next 5 if true)) }",
  "a_next_in_a_proc" => "with: proc { |one| one.tr(\"a\", (next 5 if true)) }",
  "a_return_in_a_kept_block" => "with: ->(one) { one.sub(/a/) { [1].each { return 5 }; \"\" } }",
  "a_throw" => "with: ->(one) { one.gsub(/a/) { raise \"x\" } }",
  "no_block" => "with: ->(one) { one.gsub(/a/, &nil) }",
  "no_block_two" => "with: ->(one) { one.sub(/a/, *[\"b\"]) }",
  "a_splat" => "with: ->(one) { one.gsub(*[/a/], **{}) }",
  "a_default" => "with: ->(one = 5) { one.strip }",
  "a_method_with_one_block" => "with: method(:zsize).to_proc\n  # the def is above",
  "composed" => "with: ZBLOCK >> :size.to_proc",
  "composed_before" => "with: :size.to_proc << ZBLOCK",
  "curried" => "with: ZBLOCK.curry",
  "called_otherwise" => "with: ZBLOCK.dup.tap { |run| run.define_singleton_method(:call) { |_| 5 } }",
  "twice" => "with: ->(one) { one.strip }\n  normalizes :uid, with: ->(one) { one.size }",
  "twice_the_other_way" => "with: ->(one) { one.size }\n  normalizes :uid, with: ->(one) { one.to_s }",
  "two_columns" => "with: ->(one) { one.strip }\n  normalizes :uid, :keep_alive_timeout, with: ->(one) { one.to_sym }",
  "evaled" => "with: ->(one) { one.strip }\n  class_eval(\"normalizes :uid, with: ->(one) { one.size }\", __FILE__, __LINE__ - 1)",
  "a_shadow" => "with: ->(one) { one.gsub(/a/, (one = 5).to_s) }",
  "own_first" => "with: ->(one) { one.first(1).chars }",
  "a_condition" => "with: ->(one) { one.strip if one.size > 9 }",
  "a_rescue" => "with: ->(one) { one.strip rescue 5 }",
  "bytes" => "with: ->(one) { one.strip.bytes }",
  "a_symbol" => "with: :size.to_proc",
  "an_object" => "with: Struct.new(:x) { def call(_) = 5 }.new(1)",
  "decorated" => "with: ->(one) { one.strip }\n  decorate_attributes([:uid]) { |_, _| ActiveModel::Type::Value.new }",
  "a_format" => "with: ->(one) { one.truncate(1, omission: (return 5 if true)) }"
}
names = together.keys
models = together.to_h { |n, how| ["app/models/zn_#{n}.rb", "class Zn#{n.camelize} < ApplicationRecord\n  self.table_name = \"zslots\"\n  ZBLOCK = ->(one) { one.strip }\n  def self.zsize(one) = [one].each { |two| two.strip }.size\n  normalizes :uid, #{how}\nend\n"] }
use = ->(list) { "class Zuse\n" + list.map { |n| "  def z_#{n} = Zn#{n.camelize}.new(uid: \"a b\").uid\n" }.join + "end\n" }
alone = lambda do |name, text, more|
  [name, { "app/models/zn_x.rb" => "#{text[0]}class ZnX < ApplicationRecord\n  self.table_name = \"zslots\"\n  normalizes :uid, with: ->(one) { one.strip }\n#{text[1]}end\n", "app/models/zuse.rb" => "class Zuse\n#{more[1]}  def z_x = ZnX.new(uid: \"a b\").uid\n  def z_below = ZnLow.new(uid: \"a b\").uid\nend\n", "app/models/zn_low.rb" => "class ZnLow < ZnX\n#{more[2]}end\n" }.merge(more[0]), "Zuse"]
end
[["together", models.merge("app/models/zuse.rb" => use.(names)), "Zuse"],
 alone.("right", ["", ""], [{}, "", ""]),
 alone.("a refinement", ["module Zref\n  refine(String) { def strip = 5 }\nend\nusing Zref\n\n", ""], [{}, "", ""]),
 alone.("String opened", ["", ""], [{ "config/initializers/zz.rb" => "class String\n  def strip = 5\nend\n" }, "", ""]),
 alone.("String opened late", ["", ""], [{ "app/models/zlate.rb" => "class Zlate\n  def go = String.define_method(:strip) { |*| 5 }\nend\n" }, "  def initialize = Zlate.new.go\n", ""]),
 alone.("a module in String late", ["", ""], [{ "app/models/zlate.rb" => "class Zlate\n  def go = String.prepend(Zfive)\nend\n", "app/models/zfive.rb" => "module Zfive\n  def strip = 5\nend\n" }, "  def initialize = Zlate.new.go\n", ""]),
 alone.("normalizes late", ["", ""], [{ "app/models/zlate.rb" => "class Zlate\n  def go = ZnX.normalizes(:uid, with: ->(one) { one.size })\nend\n" }, "  def initialize = Zlate.new.go\n", ""]),
 alone.("normalizes late by a send", ["", "  def self.zgo(how) = send(how, :uid, with: ->(one) { one.size })\n"], [{}, "  def initialize = ZnX.zgo(:normalizes)\n", ""]),
 alone.("below", ["", ""], [{}, "", "  normalizes :uid, with: ->(one) { one.size }\n"]),
 alone.("the type of the column", ["", ""], [{ "config/initializers/zz.rb" => "ActiveSupport.on_load(:active_record) { ActiveModel::Attributes::Normalization::NormalizedValueType.prepend(Module.new { def cast(one) = 5 }) }\n" }, "", ""])]
