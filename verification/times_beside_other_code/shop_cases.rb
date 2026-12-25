# frozen_string_literal: true

# A time that answers a method of its own no more, by code that runs after the boot, in a booted Shop. ONLY picks the
# forms, by names with commas. `../views_and_cycles/truth.rb` asks Ruby for each value.
quiet = "module Quiet\n  def subscribed = super\nend\n"
maths = "module Pricing\n  module Math\n    def double(one) = one * 2\n  end\nend\n"
got = "def got = Time.current.beginning_of_month.to_s\n  def sum = (Time.current - 1.day).class.name"
go = ->(late) { "class TimeGo\n  #{got}\n  def day = Time.current.beginning_of_month\n  def less = Time.current - 1.day\n  def go = #{late}\nend\n" }
stamp = "class Stamp\n  def self.now = Time.now\nend\n"
low = "class LowStamp < Stamp\n  def change(*) = 's'\nend\n"
held = "class TimeGo\n  def day(at) = at.beginning_of_month\n  def first = day(Time.now)\nend\n"
zone = "ActiveSupport::TimeWithZone"
SCRIPTS = { "config/sigfactory.rb" => "Sigfactory.check_scripts = true\nSigfactory.infer_types = true\n" }.freeze
FORMS = {
  "right" => [{ "app/models/quiet.rb" => quiet, "app/models/time_go.rb" => go.("#{zone}.prepend(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.day }", :zoned, "TimeGo#day"],
  "right_less" => [{ "app/models/quiet.rb" => quiet, "app/models/time_go.rb" => go.("#{zone}.prepend(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :zoned, "TimeGo#less"],
  "by_path" => [{ "app/models/pricing/math.rb" => maths, "app/models/time_go.rb" => go.("#{zone}.prepend(Arel::Math)") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :arel, "TimeGo#less"],
  "inside" => [{ "app/models/pricing/math.rb" => maths, "config/initializers/arel_later.rb" => "module Arel\n  def self.later = ::#{zone}.prepend(Math)\nend\n", "app/models/time_go.rb" => go.("Arel.later") },
               "TimeGo.new.then { |one| one.go; $given = one.less }", :arel, "TimeGo#less"],
  "inside_checked" => [{ "app/models/pricing/math.rb" => maths, "app/models/arel_later.rb" => "module ArelLater\nend\n\nmodule Arel\n  def self.later = ::#{zone}.prepend(Math)\nend\n", "app/models/time_go.rb" => go.("(ArelLater; Arel.later)") },
                       "TimeGo.new.then { |one| one.go; $given = one.less }", :arel, "TimeGo#less"],
  "inside_send" => [{ "app/models/pricing/math.rb" => maths, "app/models/arel_later.rb" => "module ArelLater\nend\n\nmodule Arel\n  def self.later = Math.then { |one| ::#{zone}.prepend(one) }\nend\n", "app/models/time_go.rb" => go.("(ArelLater; Arel.later)") },
                    "TimeGo.new.then { |one| one.go; $given = one.less }", :arel, "TimeGo#less"],
  "outside_own" => [{ "app/models/quiet.rb" => quiet.sub("subscribed = super", "beginning_of_month = 's'"), "config/initializers/later.rb" => "module Later\n  def self.go = #{zone}.prepend(Quiet)\nend\n", "app/models/time_go.rb" => go.("Later.go") }, "TimeGo.new.then { |one| one.go; $given = one.day }", "\"s\"", "TimeGo#day"],
  "outside_library" => [{ "config/initializers/later.rb" => "module Later\n  def self.go = #{zone}.prepend(Arel::Math)\nend\n", "app/models/time_go.rb" => go.("Later.go") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :arel, "TimeGo#less"],
  "migration_later" => [{ "db/migrate/20250101000000_add_notes.rb" => "class AddNotes < ActiveRecord::Migration[8.1]\n  def change = nil\n  def later = #{zone}.prepend(Arel::Math)\nend\n", "app/models/time_go.rb" => go.("1") }, "load \"db/migrate/20250101000000_add_notes.rb\"; AddNotes.new.later; $given = TimeGo.new.less", :arel, "TimeGo#less"],
  "concern_block" => [{ "app/models/quiet.rb" => "module Quiet\n  extend ActiveSupport::Concern\n  included do\n    prepend Arel::Math\n  end\n  def subscribed = super\nend\n", "app/models/time_go.rb" => go.("#{zone}.include(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :arel, "TimeGo#less"],
  "concern_block_right" => [{ "app/models/quiet.rb" => "module Quiet\n  extend ActiveSupport::Concern\n  included do\n    attr_reader :seen\n  end\n  def subscribed = super\nend\n", "app/models/time_go.rb" => go.("#{zone}.include(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :zoned, "TimeGo#less"],
  "class_side" => [{ "app/models/quiet.rb" => "module Quiet\n  def current = Date.new(2020, 1, 1)\nend\n", "app/models/time_go.rb" => go.("Time.singleton_class.prepend(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :date, "TimeGo#less"],
  "class_side_library" => [{ "app/models/quiet.rb" => "module Quiet\n  def self.prepended(kind) = kind.singleton_class.prepend(Loud)\n  def subscribed = super\nend\n", "app/models/loud.rb" => "module Loud\n  def current = Date.new(2020, 1, 1)\nend\n", "app/models/time_go.rb" => go.("Time.prepend(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.less }", :date, "TimeGo#less"],
  "missing" => [{ "app/models/quiet.rb" => quiet.sub("end\n", "  def method_missing(*) = 's'\nend\n"), "app/models/time_go.rb" => go.("#{zone}.prepend(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.day }", "\"s\"", "TimeGo#day"],
  "missing_own" => [{ "app/models/quiet.rb" => quiet.sub("  def subscribed = super\n", "  def method_missing(name, ...) = name == :beginning_of_month ? 's' : super\n"), "app/models/time_go.rb" => go.("#{zone}.prepend(Quiet)") }, "TimeGo.new.then { |one| one.go; $given = one.day }", "\"s\"", "TimeGo#day"],
  "low_right" => [{ "app/models/time_go.rb" => held }, "$given = TimeGo.new.first", :time, "TimeGo#day"],
  "stamp" => [{ **SCRIPTS, "app/models/stamp.rb" => stamp, "script/shift.rb" => "Stamp = Time\n#{low}TimeGo.new.then { |one| $given = one.day(LowStamp.now) }\n", "app/models/time_go.rb" => held }, "load \"script/shift.rb\"", "\"s\"", "TimeGo#day"],
  "stamp_lib" => [{ **SCRIPTS, "app/models/stamp.rb" => stamp, "lib/shift.rb" => "Object.const_set(:Stamp, Time)\n#{low}class Shift\n  def go = TimeGo.new.day(LowStamp.now)\nend\n", "app/models/time_go.rb" => held }, "load \"lib/shift.rb\"; $given = Shift.new.go", "\"s\"", "TimeGo#day"],
  "stamp_made" => [{ **SCRIPTS, "app/models/stamp.rb" => stamp, "script/shift.rb" => "Stamp = Time\n#{low}", "app/models/time_go.rb" => held.sub("Time.now)", "made)\n  def made(kind = Stamp) = kind.now") }, "load \"script/shift.rb\"; $given = TimeGo.new.then { |one| one.day(one.made(LowStamp)) }", "\"s\"", "TimeGo#day"],
  "low_beside" => [{ **SCRIPTS, "app/models/stamp.rb" => stamp, "script/shift.rb" => low, "app/models/time_go.rb" => held.sub("Time.now)", "made)\n  def made(kind = Stamp) = kind.now") }, "$given = TimeGo.new.first", :time, "TimeGo#day"],
  "two_parents" => [{ **SCRIPTS, "app/models/stamp.rb" => stamp, "script/one.rb" => low, "script/two.rb" => "#{low.sub("Stamp\n", "Time\n")}TimeGo.new.then { |one| $given = one.day(LowStamp.now) }\n", "app/models/time_go.rb" => held }, "load \"script/two.rb\"", "\"s\"", "TimeGo#day"]
}.transform_values { |files, ask, value, target| [files, ask, value, target] }
SEED = "$given = nil; Time.zone = \"UTC\""
only = ENV.fetch("ONLY", "right").split(",")
picked = FORMS.slice(*only)
# The modules that the Shop itself prepends hold the same types, so they are taken away.
PLAIN = %w[blank_errors error_summary].to_h { ["app/services/overrides/#{_1}_override.rb", "module Overrides\n  module #{_1.split("_").map(&:capitalize).join}Override\n  end\nend\n"] }.merge("app/services/shipping_quote.rb" => "class ShippingQuote\nend\n").freeze
SHOP = { "write" => picked.values.map(&:first).inject(:merge).merge(PLAIN) }.freeze
# bin/probe wants a literal: 1 stands for a value of a class that has none, so its row is read by its type.
TARGETS = ENV["TARGET"]
CASES = picked.map { |name, (_, _, value, target)| [name, nil, value.is_a?(Symbol) ? "1" : value, TARGETS || target] }.freeze
