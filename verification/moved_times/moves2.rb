# frozen_string_literal: true

# Classes below Time or Date again, in other files and by other names, and Date.current.
one = ->(name, files, a, b, moves) { [name, { "app/services/qq.rb" => "class Qq\n  def zmade = [#{a}, #{b}].last\n#{moves.each_with_index.map { |m, n| "  def zm#{n} = zmade.#{m}\n" }.join}  def zctl = Date.current\n  def zcts = Date.current.tomorrow\nend\n" }.merge(files), "Qq"] }
z = "class Zday < Date\n  def advance(options) = 1\nend\n"
day = ["Date.today", "Zday.today"]
[
  one["control", {}, "Date.today", "Date.current", %w[tomorrow next_week beginning_of_month to_s]],
  one["advance, in an initializer", { "config/initializers/zday.rb" => z }, *day, %w[tomorrow]],
  one["change, in an initializer", { "config/initializers/zday.rb" => z.sub("advance", "change") }, *day, %w[beginning_of_month]],
  one["advance, in lib/", { "lib/zday.rb" => z }, "Date.today", "(require Rails.root.join(\"lib/zday\"); Zday.today)", %w[tomorrow]],
  one["Class.new, by a name put together", { "lib/zday.rb" => "Zday = Class.new([Date].first) { def advance(options) = 1 }\n" }, "Date.today", "(require Rails.root.join(\"lib/zday\"); Zday.today)", %w[tomorrow]],
  one["a file of another name", { "lib/zday.txt" => z }, "Date.today", "(load Rails.root.join(\"lib/zday.txt\").to_s; Zday.today)", %w[tomorrow]],
  one["a module in a class below", { "config/initializers/zday.rb" => "module Zmix\n  def advance(options) = 1\nend\nclass Zday < Date\n  include Zmix\nend\n" }, *day, %w[tomorrow]],
  one["a class below DateTime", { "config/initializers/zday.rb" => "class Zday < DateTime\n  def advance(options) = 1\nend\n" }, "DateTime.now", "Zday.now", %w[tomorrow]],
  one["Date.current replaced", { "config/initializers/zday.rb" => "Date.singleton_class.prepend(Module.new { def current = 1 })\n" }, "Date.today", "Date.today", %w[tomorrow]],
  one["DateTime.current on a list of classes", { "app/services/qq2.rb" => "class Qq2\n  def z = 1\nend\n" }, "Date.today", "[Date, DateTime].last.current", %w[tomorrow]],
  one["today replaced under current", { "config/initializers/zday.rb" => "class Date\n  def self.today = 1\nend\n" }, "Date.current", "Date.current", %w[to_s]],
  one["no zone", { "config/initializers/zday.rb" => "Rails.application.config.after_initialize { Time.zone_default = nil }\n" }, "Date.today", "Date.current", %w[tomorrow]]
]
