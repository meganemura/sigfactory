# A length of time given to a library's number of the same name as a column. The column's reader keeps its type, and each way for it to give a length must not.
slot = "class Slot < ApplicationRecord\n  self.table_name = \"zslots\"\nMORE  def fill(given)\n" + %w[uid gid open_timeout read_timeout write_timeout keep_alive_timeout ssl_timeout].map { "    self.#{_1} = given\n" }.join + "  end\nend\n"
set = "class Zset\n  def set\n    one = Etc.getpwuid(0)\n    one.uid = 5.minutes\n    one.gid = 5.minutes\n    one.uid\n  end\n  def wait\n    one = Net::HTTP.new(\"a\")\n" + %w[open_timeout read_timeout write_timeout keep_alive_timeout ssl_timeout].map { "    one.#{_1} = 5.minutes\n" }.join + "    one.open_timeout\n  end\nend\n"
mk = "Slot.new.tap { |one| one.fill(5.minutes) }"
kept = "Slot.create!.tap { |one| one.update_columns(uid: 5.minutes, gid: 5.minutes, open_timeout: 5.minutes, read_timeout: 5.minutes, write_timeout: 5.minutes) }"
etc = "Etc.getpwuid(0).tap { |one| one.uid = 5.minutes }"
ways = %w[uid gid open_timeout read_timeout write_timeout keep_alive_timeout ssl_timeout].to_h { [_1, "#{mk}.#{_1}"] }.merge(
  %w[uid gid open_timeout read_timeout write_timeout].to_h { ["kept_#{_1}", "#{kept}.#{_1}"] }).merge(
  "both" => "[#{mk}, #{etc}].last.uid", "line" => "[#{mk}.uid, #{etc}.uid].last", "line_or" => "(#{etc} || #{mk}).uid",
  "library" => "Etc.getpwuid(0).then { |one| one.uid = 5.minutes; one.uid }",
  "sent" => "#{mk}.public_send(:uid)", "mapped" => "[#{mk}].map(&:uid).first", "mapped_etc" => "[#{etc}].map(&:uid).first",
  "was" => "#{mk}.uid_in_database", "changed" => "#{mk}.uid_change", "attrs" => "#{mk}.attributes[\"uid\"]", "index" => "#{mk}[:uid]",
  "plucked" => "Slot.create!(uid: 5.minutes).then { Slot.pluck(:uid).last }", "summed" => "Slot.create!(gid: 5.minutes).then { Slot.sum(:gid) }",
  "below" => "Slowslot.new.uid", "below_gid" => "Slowslot.new.gid", "found" => "Slot.create!(uid: 5.minutes).then { Slot.last.uid }")
use = "class Zuse\n" + ways.map { |n, b| "  def z_#{n} = #{b}\n" }.join + "end\n"
base = ->(more, files = {}) { { "app/models/slot.rb" => slot.sub("MORE", more), "app/models/zset.rb" => set, "app/models/zuse.rb" => use, "app/models/slowslot.rb" => "class Slowslot < Slot\nend\n" }.merge(files) }
late = ->(go) { base.("", { "app/models/zlate.rb" => "class Zlate\n  def go = #{go}\nend\n", "app/models/zuse.rb" => use.sub("class Zuse\n", "class Zuse\n  def initialize = Zlate.new.go\n") }) }
[["plain", base.(""), "Zuse"],
 ["normalizes", base.("  normalizes :uid, with: ->(one) { 5.minutes }\n  normalizes :gid, with: ->(one) { 5.minutes }\n"), "Zuse"],
 ["below", base.("", { "app/models/slowslot.rb" => "class Slowslot < Slot\n  def uid = 5.minutes\n  def gid = 5.minutes\nend\n" }), "Zuse"],
 ["below by a type", base.("", { "app/models/slowslot.rb" => "class Slowslot < Slot\n  attribute :uid, Zlength.new\n  after_initialize { self.uid = 1 }\nend\n", "app/models/zlength.rb" => "class Zlength < ActiveModel::Type::Value\n  def cast(_) = 5.minutes\nend\n" }), "Zuse"],
 ["the type opened", base.("", { "config/initializers/zz.rb" => "ActiveModel::Type::String.class_eval { def cast(one) = one }\nActiveModel::Type::Integer.prepend(Module.new { def cast(one) = one })\nActiveModel::Type::ImmutableString.class_eval { def cast(one) = one }\n" }), "Zuse"],
 ["the type opened late", late.("ActiveModel::Type::Integer.define_method(:cast) { |one| one }"), "Zuse"],
 ["registered", base.("", { "config/initializers/zz.rb" => "class Zkeep < ActiveModel::Type::Value\nend\nActiveRecord::Type.register(:string, Zkeep, override: true)\n" }), "Zuse"],
 ["late attribute", late.("Slot.attribute(:uid, ActiveModel::Type::Value.new)"), "Zuse"],
 ["late decorate", late.("Slot.decorate_attributes([:uid]) { |_, _| ActiveModel::Type::Value.new }"), "Zuse"],
 ["a reader made late", late.("Slot.define_method(:uid) { 5.minutes }"), "Zuse"],
 ["one object", late.("Slot.new.tap { |one| one.define_singleton_method(:uid) { 5.minutes } }"), "Zuse"],
 ["to_s of a length", base.("", { "config/initializers/zz.rb" => "class ActiveSupport::Duration\n  def to_s = self\n  def to_i = self\n  def to_f = self\nend\n" }), "Zuse"]]
