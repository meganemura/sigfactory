# frozen_string_literal: true

# The third round: a name in hand goes to a library's method that defines one
# by it, and something in the texts looks as if another method answered. One
# booted shop a form (`ONLY` picks one, `NAMES=1` lists them).
# `FILE=third_shop_cases.rb` with values.rb prints what Ruby gives.
# [name, files, the reader's body, x at run time, value]
NIL = "[\"nil\", \"?\"].join"
RECORD = "class Crate < ApplicationRecord\n  self.table_name = \"coupons\"\n"
MADE = "Crate.make([#{NIL}.to_sym])"
FORMS = [
  ["control", {}, "x.nil?", "1", "false"],
  ["a twin in another module has a def of the name", { "app/models/crate.rb" => "#{RECORD}  def self.make(name) = scope(name, -> { where(percent: 3) })\nend\n", "app/models/coupon/crate.rb" => "class Coupon::Crate\n  def self.scope(*) = 1\nend\n" }, "x.nil?", "Crate.tap { _1.make(#{NIL}) }", "[]"],
  ["a twin in another module, the class named", { "app/models/crate.rb" => "#{RECORD}end\n", "app/models/coupon/crate.rb" => "class Coupon::Crate\n  def self.scope(*) = 1\nend\n", "app/models/crate_maker.rb" => "class CrateMaker\n  def go(name) = Crate.scope(name, -> { where(percent: 3) })\nend\n" }, "x.nil?", "Crate.tap { CrateMaker.new.go(#{NIL}) }", "[]"],
  ["a def of the name on the objects, the call in a block of the class", { "app/models/crate.rb" => "#{RECORD}  def scope(*) = 1\n  def self.make(names) = names.each { |name| scope(name, -> { where(percent: 3) }) }\nend\n" }, "x.nil?", "Crate.tap { _1.make([#{NIL}]) }", "[]"],
  ["a class of the app with the last name of Ruby's", { "app/models/crate.rb" => "class Crate\n  def self.make(names) = Data.define(*names).new(3)\nend\n", "app/models/coupon/data.rb" => "class Coupon::Data\n  def self.define(*) = 1\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class under a constant written by or", { "app/models/crate.rb" => "class Crate\n  KIND ||= Data\n  def self.make(names) = KIND.define(*names).new(3)\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class under one of two constants", { "app/models/crate.rb" => "class Crate\n  KIND, SIZE = Data, 1\n  def self.make(names) = KIND.define(*names).new(3)\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class under a constant by its path", { "app/models/crate.rb" => "class Crate\n  Crate::KIND = Data\n  def self.make(names) = KIND.define(*names).new(3)\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class under a constant by const_set", { "app/models/crate.rb" => "class Crate\n  const_set(:KIND, Data)\n  def self.make(names) = KIND.define(*names).new(3)\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class that a new gives", { "app/models/crate.rb" => "class Crate\n  def self.new = Data\n  def self.make(names)\n    kind = Crate.new\n    kind.define(*names).new(3)\n  end\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class from its name", { "app/models/crate.rb" => "class Crate\n  def self.make(names) = \"Data\".constantize.define(*names).new(3)\nend\n" }, "x.nil?", MADE, "3"],
  ["Ruby's class from the class of an object", { "app/models/crate.rb" => "class Crate\n  ROW = Data.define(:size)\n  def self.make(names) = ROW.superclass.define(*names).new(3)\nend\n" }, "x.nil?", MADE, "3"],
  ["a block that runs on another class, the class around it has both defs", { "app/models/crate.rb" => "#{RECORD}end\n", "app/models/crate_maker.rb" => "class CrateMaker\n  def self.scope(*) = 1\n  def scope(*) = 1\n  def go(name) = Crate.class_eval { scope(name, -> { where(percent: 3) }) }\nend\n" }, "x.nil?", "Crate.tap { CrateMaker.new.go(#{NIL}) }", "[]"],
  ["a block that a method of the app runs on another class, both defs", { "app/models/crate.rb" => "#{RECORD}  def self.open(&) = class_exec(&)\nend\n", "app/models/crate_maker.rb" => "class CrateMaker\n  def self.scope(*) = 1\n  def scope(*) = 1\n  def go(name) = Crate.open { scope(name, -> { where(percent: 3) }) }\nend\n" }, "x.nil?", "Crate.tap { CrateMaker.new.go(#{NIL}) }", "[]"],
  ["a name frozen in a constant", { "app/models/crate.rb" => "class Crate\n  NAMES = [%w[nil ?].join.to_sym].freeze\n  def self.make(_) = Data.define(*NAMES).new(3)\nend\n" }, "x.nil?", MADE, "3"]
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "write" => FORM[1].merge("config/sigfactory.rb" => "Sigfactory.infer_types = true\n", "app/models/crate_reader.rb" => "class CrateReader\n  def held(x) = #{FORM[2]}\nend\n") }.freeze
CASES = [[FORM[0], nil, FORM[4], "CrateReader#held"]].freeze
