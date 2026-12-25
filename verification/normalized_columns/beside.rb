# The same late change of String, beside a plain body that calls the same method.
[["plain bodies beside it", { "app/models/zn_x.rb" => "class ZnX < ApplicationRecord\n  self.table_name = \"zslots\"\n  normalizes :uid, with: ->(one) { one.swapcase }\nend\n",
  "app/models/zlate.rb" => "class Zlate\n  def go = String.define_method(:swapcase) { |*| 5 }\nend\n",
  "app/models/zuse.rb" => "class Zuse\n  def initialize = Zlate.new.go\n  def z_plain = \"a\".swapcase\n  def z_x = ZnX.new(uid: \"a b\").uid\nend\n" }, "Zuse"]]
.push(["plain titleize beside it", { "app/models/zn_x.rb" => "class ZnX < ApplicationRecord\n  self.table_name = \"zslots\"\n  normalizes :uid, with: ->(one) { one.titleize }\nend\n",
  "app/models/zlate.rb" => "class Zlate\n  def go = ActiveSupport::Inflector.define_singleton_method(:titleize) { |*, **| 5 }\nend\n",
  "app/models/zuse.rb" => "class Zuse\n  def initialize = Zlate.new.go\n  def z_plain = \"a\".titleize\n  def z_x = ZnX.new(uid: \"a b\").uid\nend\n" }, "Zuse"])
