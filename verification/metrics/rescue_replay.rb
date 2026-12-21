# frozen_string_literal: true

require "json"
require_relative "rescue_runtime"
require_relative "../lean/selector_replay"

module RescueReplay
  module_function

  def natural(n)
    raise ArgumentError unless n.is_a?(Integer) && n.positive?
    n
  end

  def row(r)
    case r.fetch("status")
    when "missing", "autoload", "shadow", "nonclass"
      raise ArgumentError unless r.keys.sort == %w[name status]
      "none"
    when "observed"
      natural(r.fetch("depth"))
      id = natural(r.fetch("identity"))
      d, s = r.fetch_values("direct", "standard")
      raise ArgumentError unless [d, s].all? { |v| v == true || v == false }
      raise ArgumentError if d && r.fetch("parent") != "StandardError"
      "some ⟨#{id}, #{d}, #{s}⟩"
    else
      raise ArgumentError
    end
  end

  def guard(report, file, owner, selector)
    digest, _, names = RescueRuntime.source(file, owner, selector.to_sym)
    raise ArgumentError unless [2, 3].include?(report["schema"]) && report["schema"].is_a?(Integer)
    raise ArgumentError if report["schema"] == 3 && report["lexical"] != "top_level_definition"
    raise ArgumentError unless report.fetch_values("code", "status", "source", "owner", "selector") ==
                               ["iseq_match", "collected", digest, owner, selector]
    raise ArgumentError if report["schema"] == 3 && report["origin"] != "compiled_child"
    raise ArgumentError unless report["ruby"].is_a?(String) && !report["ruby"].empty?
    rows, pairs = report.fetch_values("rows", "pairs")
    raise ArgumentError unless rows.is_a?(Array) && rows.map { |r| r.fetch("name") } == names
    raise ArgumentError unless pairs.is_a?(Array) && pairs.size == names.size - 1
    raise ArgumentError unless pairs.all? { |v| %w[candidate rejected unconfirmed].include?(v) }
    observed = rows.select { |r| r["status"] == "observed" }
    raise ArgumentError unless observed.map { |r| r["depth"] }.uniq.size <= 1
    observed.group_by { |r| r.fetch("identity") }.each_value do |group|
      raise ArgumentError unless group.map { |r| r.fetch_values("parent", "direct", "standard") }.uniq.one?
    end
    "#guard replay [#{rows.map { |r| row(r) }.join(', ')}] == [#{pairs.map { |v| ".#{v}" }.join(', ')}]"
  end
end

if $PROGRAM_NAME == __FILE__
  abort "REPORT SOURCE OWNER METHOD" unless ARGV.size == 4
  report = JSON.parse(File.read(ARGV.shift))
  if report["status"] == "unconfirmed"
    puts "unconfirmed"
    exit 2
  end
  abort "lexical evidence missing: recapture with RescueRuntime::Lexical" unless report["schema"] == 3
  line = RescueReplay.guard(report, *ARGV)
  SelectorReplay.verify(["import RescueReplay", "open Sigfactory.RescueReplay", line])
  puts JSON.generate(report.fetch("pairs").tally)
end
