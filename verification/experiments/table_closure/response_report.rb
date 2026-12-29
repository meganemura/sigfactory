# frozen_string_literal: true

require "json"

def read_rows(path)
  rows = JSON.parse(File.read(path)).fetch("files")
  raise "Repeated source" unless rows.map { _1.fetch("path") }.uniq.size == rows.size
  rows.to_h { [_1.fetch("path"), _1] }
end

def roots(rows)
  rows.values.sum do |file|
    calls = file.fetch("calls", [])
    index = calls.group_by { _1.values_at("start", "end") }
    calls.count do |call|
      next unless call["kind"] == "untyped"
      root = call.fetch("receiver_chain", []).take_while { _1["type"] == "untyped" }.last
      next unless root && root["node"] == "send"
      targets = index.fetch(root.values_at("start", "end"), [])
      targets.one? && targets.first["method_decls"] == ["::ActionDispatch::Integration::Runner#response"]
    end
  end
end

def delta(a, b)
  raise "Different files" unless a.keys.sort == b.keys.sort
  plus = minus = matched = 0
  changes = Hash.new(0)
  a.each do |path, old|
    fresh = b.fetch(path)
    raise "Changed status" unless old["status"] == fresh["status"]
    left, right = [old, fresh].map do |f|
      f.fetch("diagnostics", []).map { _1.values_at("code", "start", "end", "message", "header") }.tally
    end
    (left.keys | right.keys).each do |key|
      n = right.fetch(key, 0) - left.fetch(key, 0)
      plus += n if n.positive?
      minus -= n if n.negative?
    end
    first, last = [old, fresh].map do |f|
      f.fetch("calls", []).group_by do |c|
        method = c["method_name"] == "shopresp" ? "response" : c["method_name"]
        [method, c["start"], c["end"]]
      end
    end
    raise "Unpaired calls" unless first.size == last.size && first.keys.all? { first[_1].one? && last[_1]&.one? }
    matched += (first.keys | last.keys).count do |key|
      x, y = first[key].first, last[key].first
      changes[[x["kind"], y["kind"]]] += 1 unless x["kind"] == y["kind"]
      true
    end
  end
  puts "paired #{matched}, changed #{changes}, diagnostic additions #{plus}, removals #{minus}"
end

base, control, proposed = ARGV.map { read_rows(_1) }
puts "unknown calls rooted at response #{roots(base)}"
delta(base, control)
delta(control, proposed)
puts "helper answers #{proposed.values.flat_map { _1.fetch("calls", []) }.select { _1["method_name"] == "shopresp" }.map { _1["return_type"] }.tally}"
