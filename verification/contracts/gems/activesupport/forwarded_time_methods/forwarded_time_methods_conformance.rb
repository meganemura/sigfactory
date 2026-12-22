# frozen_string_literal: true

# Calls a zoned time by the names it answers for Time, on the bundle's own
# Active Support, with the names Reflect reads in a booted app. Each of
# them is sent once to an object that stands in for the Time and keeps what
# it was sent, since most take arguments of their own; a few are called on
# a real time. It changes no class and no zone of the process.

require_relative "../../../conformance"

Contracts::Conformance.run("forwarded_time_methods", plan: :required) do |check|
  require "active_support/all"
  # Reflect runs inside an app's process, so it loads nothing the shop
  # lacks.
  require File.expand_path("../../../../../lib/sigfactory/reflect", __dir__)

  zoned = ActiveSupport::TimeWithZone
  # A Monday noon.
  noon = Time.utc(2026, 1, 5, 3).in_time_zone("Asia/Tokyo")
  names = Sigfactory::Reflect.expansions(nil, ["forwarded_time_methods"]).fetch("forwarded_time_methods").map { _1.fetch("statement").to_sym }

  sent = nil
  time = Class.new(BasicObject) do
    define_method(:method_missing) do |name, *arguments, **options, &block|
      sent = [name, arguments, options, block]
      :answered
    end
  end.new
  stamp = zoned.new(Time.utc(2026), noon.time_zone, time)
  # Who answers a call: the class itself, its Time through method_missing,
  # or no one.
  answered = lambda do |name, *arguments|
    missed = 0
    TracePoint.new(:call) { missed += 1 }.enable(target: zoned.instance_method(:method_missing)) { noon.public_send(name, *arguments) }
    missed.zero? ? "own" : "time"
  rescue NoMethodError
    "none"
  end
  held = lambda do |name|
    if Time.public_method_defined?(name) then "public"
    else Time.private_method_defined?(name) ? "private" : "absent"
    end
  end

  rows, declared = check.observing do
    calls = { "monday?" => [], "hour" => [], "time_zone" => [], "first_hour" => [noon], "no_such_thing" => [] }
    rows = calls.to_h { |name, arguments| [name, [zoned.public_method_defined?(name), held.(name), answered.(name, *arguments)]] }
    each = names.all? do |name|
      block = proc {}
      stamp.public_send(name, 1, by: 2, &block) == :answered && sent == [name, [1], { by: 2 }, block]
    end
    [rows, { sent: names.any? && each, complete: (Time.public_instance_methods - names).all? { zoned.public_method_defined?(_1) } }]
  end
  gave = { "monday?" => noon.monday?, "beginning_of_day" => noon.beginning_of_day, "round" => noon.round, "all_day" => noon.all_day,
           "seconds_since_midnight" => noon.seconds_since_midnight }
  check.saw(rows:, declared:, gave: gave.transform_values { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(_1)) })
end
