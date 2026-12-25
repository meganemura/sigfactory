# `normalizes` beside code elsewhere, each form in a shop of its own, with a rare method of String (swapcase) so that the app still boots.
require "active_support/all"
alone = lambda do |name, head: "", low: "", tail: "", how: "->(one) { one.swapcase }", use: "", more: {}|
  [name, { "app/models/zn_x.rb" => "#{head}class ZnX < ApplicationRecord\n  self.table_name = \"zslots\"\n  normalizes :uid, with: #{how}\n#{tail}end\n",
           "app/models/zuse.rb" => "class Zuse\n#{use}  def z_x = ZnX.new(uid: \"a b\").uid\n  def z_below = ZnLow.new(uid: \"a b\").uid\nend\n",
           "app/models/zn_low.rb" => "class ZnLow < ZnX\n#{low}end\n" }.merge(more), "Zuse"]
end
late = "  def initialize = Zlate.new.go\n"
[alone.("right swapcase"),
 alone.("String opened", more: { "config/initializers/zz.rb" => "class String\n  def swapcase = 5\nend\n" }),
 alone.("String opened late", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = String.define_method(:swapcase) { |*| 5 }\nend\n" }),
 alone.("a module in String late", use: late, more: { "app/models/zlate.rb" => "class Zlate\n  def go = String.prepend(Zfive)\nend\n", "app/models/zfive.rb" => "module Zfive\n  def swapcase = 5\nend\n" }),
 alone.("a module in Comparable, String's own", more: { "config/initializers/zz.rb" => "String.prepend(Module.new { def swapcase = 5 })\n" }),
 alone.("swapcase in a gem-like file of lib", more: { "lib/zext.rb" => "class String\n  def swapcase = 5\nend\n", "config/initializers/zz.rb" => "require Rails.root.join(\"lib/zext\")\n" }),
 alone.("enum over it", tail: "  enum :uid, { \"A B\" => \"a b\" }\n"),
 alone.("serialize over it", tail: "  serialize :uid, coder: JSON\n"),
 alone.("attribute after it", tail: "  attribute :uid, :integer\n"),
 alone.("attribute late", use: "  def initialize = ZnX.attribute(:uid, :integer)\n"),
 alone.("the column is an integer", low: "  attribute :uid, :integer\n"),
 alone.("a concern's block", how: "->(one) { one.swapcase }", more: { "app/models/concerns/zcon.rb" => "module Zcon\n  extend ActiveSupport::Concern\n  included { normalizes :uid, with: ->(one) { one.size } }\nend\n" }, tail: "  include Zcon\n"),
 alone.("a concern, below", low: "  include Zcon\n", more: { "app/models/concerns/zcon.rb" => "module Zcon\n  extend ActiveSupport::Concern\n  included { normalizes :uid, with: ->(one) { one.size } }\nend\n" })]
