# frozen_string_literal: true

# `Coupon.create(attrs.merge(code: "a"))` gives a list where `merge` gives an
# Array. Ways to give an object such a `merge` without a plain def, and ways to
# hide a call with a list on the line of one that merges. Each file or text may
# take the types of all, so run them one at a time: ONLY=mb. In the form of
# bin/probe, whose value is what the call beside each name gives in Rails.
CALL = "create(attrs.merge(code: \"a\"))"
WORDS = {
  "ma" => ["a def on Array in an initializer", { "config/initializers/zz.rb" => "class Array\n  def merge(more) = map { _1.merge(more) }\nend\n" }, CALL, "[]"],
  "mb" => ["a def on Array in vendored code", { "vendor/tracking/zz.rb" => "class Array\n  def merge(more) = map { _1.merge(more) }\nend\n", "vendor/tracking/records.rb" => :append, "append" => "require_relative \"zz\"\n" }, CALL, "[]"],
  "mc" => ["an alias on Array", { "config/initializers/zz.rb" => "Array.alias_method(:merge, :append)\n" }, CALL, "[]"],
  "md" => ["define_method with a name joined", { "config/initializers/zz.rb" => "Array.define_method(%w[mer ge].join) { |more| self }\n" }, CALL, "[]"],
  "me" => ["a singleton method of the list", { "app/models/zrows.rb" => "class Zrows\n  def self.make = [].tap { |rows| rows.define_singleton_method(:merge) { |_| self } }\nend\n" }, CALL, "Zrows.make"],
  "mf" => ["a method object of another name", { "app/models/zrows.rb" => "class Zrows\n  def self.make = [].tap { |rows| rows.define_singleton_method(:merge, rows.method(:append)) }\nend\n" }, CALL, "Zrows.make"],
  "mg" => ["a class below Hash", { "app/models/zrows.rb" => "class Zrows < Hash\n  def merge(more) = [super]\nend\n" }, CALL, "Zrows.new"],
  "mh" => ["a delegate", { "app/models/zrows.rb" => "class Zrows\n  delegate :merge, to: :zother\n  def zother = Zother.new\nend\n", "app/models/zother.rb" => "class Zother\n  def merge(more) = [more]\nend\n" }, CALL, "Zrows.new"],
  "mi" => ["super beside a call that merges", { "app/models/zcoupon.rb" => "class Zcoupon < Coupon\n  def self.create(rows = nil, more = {}) = more.empty? ? super(rows) : super(rows.merge(code: \"a\"))\nend\n" }, "Zcoupon.create(attrs)", "[]"],
  "mj" => ["a list on the next line of a chain", {}, "[1].then { create({}.merge(code: \"a\"))\n create(attrs) }", "[]"],
  "mk" => ["a call over several lines", {}, "create(\n      attrs.merge(code: \"a\")\n    ).then { create(\n      attrs[:rows]) }", "{ rows: [] }"],
  "ml" => ["a chain that ends on the line", {}, "where(code: \"none\")\n      .build(attrs.merge(code: \"a\")).then { |_| where(code: \"none\")\n      .build(attrs[:rows]) }", "{ rows: [] }"],
  "mm" => ["a symbol's method object on the line", {}, "[create({}.merge(code: \"a\")), attrs.then(&method(:create))].last", "[]"],
  "mn" => ["send on the line", {}, "[create({}.merge(code: \"a\")), send(:create, attrs)].last", "[]"],
  "mo" => ["public_send on the line", {}, "[create({}.merge(code: \"a\")), public_send(:create, attrs)].last", "[]"],
  "mp" => ["right, merge with a block", {}, "create(attrs.merge({ code: \"a\" }) { |_, a, _| a })", "right"],
  "mq" => ["merge of a list in a hash", {}, "create(attrs.merge(code: \"a\").values.first(0))", "{}"],
  "mr" => ["a break out of the argument", {}, "create((attrs.each { break [] }).then { |rows| rows })", "[1]"],
  "ms" => ["a stand-in that answers any name", { "app/models/zrows.rb" => "class Zrows < BasicObject\n  def method_missing(*) = []\nend\n" }, CALL, "Zrows.new"],
  "mt" => ["an OpenStruct with a lambda's name", { "app/models/zrows.rb" => "require \"ostruct\"\nclass Zrows\n  def self.make = Struct.new(:rows) { def respond_to_missing?(*) = true }.new([]).tap { |one| one.singleton_class.class_eval(\"def me\" + \"rge(_) = rows\") }\nend\n" }, CALL, "Zrows.make"],
  "na" => ["define_method of each of a constant", { "config/initializers/zz.rb" => "ZZ_NAMES = %i[merge].freeze\nZZ_NAMES.each { |name| Array.define_method(name) { |_| self } }\n" }, CALL, "[]"],
  "nb" => ["define_method in a def that is given the name", { "app/models/zrows.rb" => "class Zrows\n  def self.add(name) = Array.define_method(name) { |_| self }\n  def self.make = add(:merge).then { [] }\nend\n" }, CALL, "Zrows.make"],
  "nc" => ["define_method of a value from outside", { "app/models/zrows.rb" => "class Zrows\n  def self.add(name) = Array.define_method(name) { |_| self }\nend\n" }, CALL, "[]"],
  "nd" => ["a def with a name filled in, in a text", { "config/initializers/zz.rb" => "%w[merge].each { |name| Array.class_eval(\"def \#{name}(_) = self\") }\n" }, CALL, "[]"],
  "ne" => ["alias_method of a value", { "app/models/zrows.rb" => "class Zrows\n  def self.add(name) = Array.alias_method(name, :append)\nend\n" }, CALL, "[]"],
  "nf" => ["a method with a name filled in", { "config/initializers/zz.rb" => "%w[me].each { |name| Array.define_method(\"\#{name}rge\") { |_| self } }\n" }, CALL, "[]"],
  "mz" => ["right, a hash", {}, CALL, "right"]
}.freeze
MADE = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
PICKED = WORDS.select { |word, _| ENV.fetch("ONLY", word).split(",").include?(word) || word == "mz" }.freeze
files = PICKED.values.map { _1[1] }.reduce({}, :merge)
appended = files.delete("append")
files["vendor/tracking/records.rb"] = "#{File.read("#{ENV.fetch("SHOP_FROM", "test/fixture/shop")}/vendor/tracking/records.rb")}#{appended}" if appended
SHOP = {
  "write" => files,
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", PICKED.map { |word, (_, _, body, _)| "  def self.zz#{word}(attrs)\n    #{body}\n  end\n" }.join + "\n"]]
}.freeze
CASES = PICKED.map { |word, (name, _, _, value)| ["#{word} #{name}", nil, value == "right" ? MADE : "[]", "Coupon.zz#{word}"] }.freeze
