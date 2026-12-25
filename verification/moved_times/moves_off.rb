# frozen_string_literal: true

# A step of a move that code of the app answers in another way, spelled in a file of its own. One form a shop.
QQ = "class Qq\n  def zzone = Time.current.next_week\n  def zday = Time.current.beginning_of_day\n  def ztime = Time.now.next_week\n  def zdate = Date.today.next_week\n  def zend = Date.today.end_of_month\n  def zspan = Time.now.all_month.last\n  def zplus = Time.current + 1.day\n  def zadd = Date.today.tomorrow\nend\n"
one = ->(name, text, qq = QQ) { [name, { "app/services/qq.rb" => qq, "config/initializers/zz_times.rb" => text }, "Qq"] }
[
  one["control", "Rails.application.config.x.zz = 1\n"],
  one["a module prepended to the calendar's by a loop", "[DateAndTime::Calculations].each { |m| m.prepend(Module.new { def end_of_month = 1 }) }\n"],
  one["a def on Time through its singleton", "Time.singleton_class.attached_object.class_eval { def days_since(n) = 1 }\n"],
  one["change by define_method of a name", "Date.define_method(\"cha\" + \"nge\") { |*| 1 }\n"],
  one["a load hook", "ActiveSupport.on_load(:active_record) { Time.send(:define_method, :advance) { |*| 1 } }\n"],
  one["a refinement", "module Zref\n  refine(Time) { def next_week = 1 }\nend\n", "using Zref\n#{QQ}"],
  one["a day of an object", "ZZ = 1\n", "class Qq\n  def zmade = Time.now.tap { |t| def t.next_week = 1 }\n  def ztime = zmade.next_week\n  def zctl = Time.now.next_week\nend\n"],
  one["a class below Time", "class Zstamp < Time\n  def next_week = 1\nend\n", "class Qq\n  def zmade = [Time.now, Zstamp.now].last\n  def ztime = zmade.next_week\n  def zday = zmade.beginning_of_day\nend\n"],
  one["a class below Date", "class Zday < Date\n  def advance(options) = 1\nend\n", "class Qq\n  def zmade = [Date.today, Zday.today].last\n  def ztime = zmade.tomorrow\n  def zctl = Date.today.tomorrow\nend\n"],
  one["the zone's own class", "ActiveSupport::TimeZone.class_eval { def local_to_utc(t, d = true) = t }\n"],
  one["wrap", "ActiveSupport::TimeWithZone.class_eval { private def wrap_with_time_zone(t) = 1 }\n"],
  one["plus of Time", "Time.class_eval do\n  alias_method :zold, :+\n  def +(o) = o == 604800 ? 1 : zold(o)\nend\n"],
  one["no zone", "Rails.application.config.after_initialize { Time.zone_default = nil }\n"]
]
