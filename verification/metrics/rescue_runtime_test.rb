# frozen_string_literal: true

require_relative "rescue_runtime"
require_relative "../lean/selector_replay"
require "json"
require_relative "rescue_replay"

class RuntimeLeft < StandardError; end
class RuntimeRight < StandardError; end
class RuntimeBase; end
class RuntimeExample < RuntimeBase
  def exercise
    raise RuntimeLeft
  rescue RuntimeLeft
    1
  rescue RuntimeRight
    2
  end
end

def snapshot
  JSON.parse(JSON.generate(RescueRuntime.capture(__FILE__, RuntimeExample, :exercise)))
end

lines = ["import RescueLookup", "import RescueReplay", "open Sigfactory.RescueLookup Sigfactory.RescueReplay"]
def check(lines, expected)
  report = snapshot
  lines << RescueReplay.guard(report, __FILE__, "RuntimeExample", "exercise")
  raise report.inspect unless report["pairs"] == [expected]
  return if expected == "unconfirmed"

  a, b = report.fetch("rows")
  return unless [a,b].all? { |row| row["standard"] && row["direct"] }
  left, right = [a,b].map { |row| Integer(row.fetch("identity")) }
  env = %(fun s => if s == "l" then some "a" else some "b")
  ids = %(fun s => if s == "a" then #{left} else #{right})
  lines << %Q(#guard review (#{env}) ["l"] ["r"] (#{ids}) (fun _ => some 1) == #{expected == "candidate"})
end

check(lines, "candidate")
baseline = snapshot
legacy = baseline.merge("schema" => 1).reject { |k, _| k == "code" }
begin
  RescueReplay.guard(legacy, __FILE__, "RuntimeExample", "exercise")
  raise "accepted legacy evidence"
rescue KeyError, ArgumentError
  # Recapture required.
end
[->(r) { r["source"] = "stale" }, ->(r) { r["rows"].reverse! },
 ->(r) { r["rows"].pop }, ->(r) { r["pairs"].clear },
 ->(r) { r["rows"][0]["standard"] = "true" }, ->(r) { r["rows"][0]["identity"] = -1 }].each do |mutate|
  bad = snapshot
  mutate.call(bad)
  begin
    RescueReplay.guard(bad, __FILE__, "RuntimeExample", "exercise")
    raise "accepted invalid report"
  rescue ArgumentError
    next
  end
end
baseline["pairs"] = ["rejected"]
wrong = RescueReplay.guard(baseline, __FILE__, "RuntimeExample", "exercise")
lines << wrong.sub("#guard ", "#guard !(") + ")"
RuntimeBase.const_set(:RuntimeLeft, RuntimeRight)
check(lines, "unconfirmed")
RuntimeBase.send(:remove_const, :RuntimeLeft)
RuntimeExample.autoload(:RuntimeRight, "never_load_this_fixture")
check(lines, "unconfirmed")
raise unless RuntimeExample.autoload?(:RuntimeRight)
RuntimeExample.send(:remove_const, :RuntimeRight)
def RuntimeLeft.===(_) = true
check(lines, "rejected")
RuntimeLeft.singleton_class.send(:remove_method, :===)
original = Object.send(:remove_const, :RuntimeRight)
check(lines, "unconfirmed")
Object.const_set(:RuntimeRight, RuntimeLeft)
check(lines, "rejected")
Object.send(:remove_const, :RuntimeRight)
Object.const_set(:RuntimeRight, Class.new(original))
check(lines, "rejected")
raise unless RescueRuntime.capture(__FILE__, RuntimeBase, :exercise)[:status] == :unconfirmed
SelectorReplay.verify(lines)
puts "8 runtime controls"
