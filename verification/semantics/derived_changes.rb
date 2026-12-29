# frozen_string_literal: true

require "json"

# Compare the ordinary and conditional halves of two complete reports.
# Shared hypotheses describe the whole plan. They are not minimal causes.
module DerivedChanges
  extend self
  REASONS = ["singleton", "no query", "havoc", "refused", "same", "different spelling or type"].freeze

  def index(row)
    items = row.fetch("decisions")
    raise "incomplete decisions" unless items.length == row.fetch("total")

    items.each_with_object({}) do |item, by_key|
      raise "rule mismatch" unless item.fetch("rule") == row.fetch("rule")
      raise "unknown comparison outcome" unless REASONS.include?(item.fetch("reason"))
      next if item.fetch("reason") == "singleton"

      key = item.fetch_values("rule", "owner", "name")
      raise "ambiguous decision" if by_key.key?(key)
      raise "missing type" unless item.fetch("existing").is_a?(String)

      by_key[key] = item
    end
  end

  def matches?(item)
    item.fetch("reason") == "same" && item.fetch("derived") == item.fetch("existing") &&
      item.fetch("sites").empty? && item.fetch("hypotheses", []).empty?
  end

  def snapshot(rows)
    expected = [false, true].product(%w[ivar result])
    raise "expected both report modes" unless rows.map { [_1.fetch("conditional", false), _1.fetch("rule")] } == expected

    ordinary = {}
    conditional = {}
    premises = {}
    rows.first(2).zip(rows.last(2)).each do |base, extra|
      left = index(base)
      right = index(extra)
      raise "inconsistent inputs" unless left.transform_values { _1.fetch("existing") } ==
        right.transform_values { _1.fetch("existing") }

      premises[base.fetch("rule")] = extra.fetch("hypotheses").uniq.sort
      ordinary.merge!(left)
      conditional.merge!(right)
    end
    [ordinary, conditional, premises]
  end

  def compare(before, after)
    old, assuming, premises = snapshot(before)
    current, _, remaining = snapshot(after)
    gained = []
    changed = []
    lost = []
    old.each do |key, item|
      now = current[key]
      if !now || item.fetch("existing") != now.fetch("existing")
        changed << key
        next
      end
      lost << key if matches?(item) && !matches?(now)
      next unless item.fetch("reason") == "havoc" && matches?(assuming.fetch(key)) && matches?(now)
      next if premises.fetch(key.first).empty?

      gained << { key:, type: item.fetch("existing"), previous_plan_premises: premises.fetch(key.first) }
    end
    { count: gained.size, gained:, remaining:, lost_matches: lost, changed_or_missing: changed,
      new_places: current.keys - old.keys }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Expected two derived JSONL reports" unless ARGV.length == 2
  puts JSON.pretty_generate(DerivedChanges.compare(*ARGV.map { |path| File.readlines(path).map { JSON.parse(_1) } }))
end
