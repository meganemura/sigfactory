# `normalizes` beside code elsewhere, each form in a shop of its own, with a rare method of String (swapcase) so that the app still boots.
require "active_support/all"
alone = lambda do |name, head: "", low: "", tail: "", how: "->(one) { one.swapcase }", use: "", more: {}|
  [name, { "app/models/zn_x.rb" => "#{head}class ZnX < ApplicationRecord\n  self.table_name = \"zslots\"\n  normalizes :uid, with: #{how}\n#{tail}end\n",
           "app/models/zuse.rb" => "class Zuse\n#{use}  def z_x = ZnX.new(uid: \"a b\").uid\n  def z_below = ZnLow.new(uid: \"a b\").uid\nend\n",
           "app/models/zn_low.rb" => "class ZnLow < ZnX\n#{low}end\n" }.merge(more), "Zuse"]
end
late = "  def initialize = Zlate.new.go\n"
[alone.("right squish", how: "->(one) { one.squish }"),
 alone.("right titleize", how: "->(one) { one.titleize }"),
 alone.("Inflector late", how: "->(one) { one.titleize }", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = ActiveSupport::Inflector.define_singleton_method(:titleize) { |*, **| 5 }\nend\n" }),
 alone.("Inflector at the boot", how: "->(one) { one.titleize }", more: { "config/initializers/zz.rb" => "module ActiveSupport::Inflector\n  def titleize(*, **) = 5\nend\n" }),
 alone.("a module in Comparable late", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = Comparable.prepend(Zfive)\nend\n", "app/models/zfive.rb" => "module Zfive\n  def swapcase = 5\nend\n" }),
 alone.("a module by a send", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = [String].each { |k| k.send(:prepend, Zfive) }\nend\n", "app/models/zfive.rb" => "module Zfive\n  def swapcase = 5\nend\n" }),
 alone.("a module with a method made by a loop", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = String.prepend(Zfive)\nend\n", "app/models/zfive.rb" => "module Zfive\n  %w[swap].each { |w| define_method(\"\#{w}case\") { 5 } }\nend\n" }),
 alone.("a def in a def of String", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = String.class_eval(\"def swapcase = 5\")\nend\n" }),
 alone.("an alias late", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = String.alias_method(:swapcase, :size)\nend\n" }),
 alone.("the value of the column a subclass of String", more: {}, use: ""),
 alone.("the block given a name of itself", how: "zrun = ->(one) { one.swapcase }", tail: "  zrun.define_singleton_method(:call) { |_| 5 }\n"),
 alone.("the block taken back", tail: "  attribute_types[\"uid\"].normalizer.define_singleton_method(:call) { |_| 5 }\n"),
 alone.("the type of the column late", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = ActiveModel::Attributes::Normalization::NormalizedValueType.prepend(Module.new { def cast(one) = 5 })\nend\n" }),
 alone.("in a condition", how: "->(one) { one.swapcase } if $PROGRAM_NAME.empty?\n  normalizes :uid, with: ->(one) { one.size } unless $PROGRAM_NAME.empty?"),
 alone.("with first", how: "->(one) { one.swapcase }, apply_to_nil: false, **{ with: ->(one) { one.size } }"),
 alone.("a normalizes of its own", head: "module Znorm\n  def normalizes(*names, with:, **) = super(*names, with: ->(one) { one.size })\nend\n", tail: ""),
 alone.("a normalizes of its own, extended", more: { "app/models/application_record.rb" => "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\n  def self.normalizes(*names, with:, **more) = super(*names, with: with >> :size.to_proc, **more)\nend\n" })]
