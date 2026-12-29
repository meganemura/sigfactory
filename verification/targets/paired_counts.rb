# frozen_string_literal: true

require_relative "rename_counts"

module PairedCounts
  module_function

  # Keep all rows with a repeated identity. A missing key is not a type.
  def measured(path)
    results = JSON.parse(File.read(path))
    %w[methods variables parameters].flat_map do |part|
      results.fetch(part).map { |row| [[part, row.except("type", "reason")], row.fetch("type")] }
    end.group_by(&:first).transform_values { |rows| rows.map(&:last).compact.reject { _1 == "untyped" }.sort }
  end

  def findings(path)
    JSON.parse(File.read(path)).fetch("diagnostics").map do |row|
      row.values_at("path", "line", "column", "id", "message")
    end.tally
  end

  # A method can give a block a new type even if all three headline
  # counts stay put. Compare the generated block parameters separately.
  def blocks(root)
    prefix = File.join(root, "sig", "sigfactory")
    files = Dir.glob("**/*.rbs", base: prefix)
    raise "Missing signatures" if files.empty?

    files.flat_map do |file|
      File.readlines(File.join(prefix, file)).filter_map do |line|
        match = line.match(/\A\s*def (.+?): .*?\?\{ \((.+?)\) -> untyped \}/)
        next unless match && !%w[? untyped].include?(match[2])

        [file, match[1], match[2]]
      end
    end.tally
  end

  def compare_blocks(a, b)
    old = blocks(a)
    fresh = blocks(b)
    { before: old.values.sum, after: fresh.values.sum,
      added: fresh.sum { |k, n| [n - old.fetch(k, 0), 0].max },
      removed: old.sum { |k, n| [n - fresh.fetch(k, 0), 0].max } }
  end

  def compare(a, b)
    old, fresh = [a, b].map { |p| measured("#{p}/.sigfactory/results.json") }
    start, finish = [a, b].map { |p| findings("#{p}.json") }
    more = finish.sum { |entry, n| [n - start.fetch(entry, 0), 0].max }
    less = start.sum { |entry, n| [n - finish.fetch(entry, 0), 0].max }
    totals = { before: old.values.sum(&:size), after: fresh.values.sum(&:size), added: 0, lost: 0, changed: 0,
               findings_before: start.values.sum, findings_after: finish.values.sum, new_findings: more, removed_findings: less }
    (old.keys | fresh.keys).each do |k|
      left = old.fetch(k, [])
      right = fresh.fetch(k, [])
      next if left == right

      totals[:added] += [right.size - left.size, 0].max
      totals[:lost] += [left.size - right.size, 0].max
      totals[:changed] += [left.size, right.size].min - (left.tally.sum { |t, n| [n, right.count(t)].min })
    end
    totals[:block_parameters] = compare_blocks(a, b)
    totals
  end
end

if $PROGRAM_NAME == __FILE__
  root, output = ARGV
  rows = {}
  original = nil
  comparison = PairedCounts.compare("#{root}/before", "#{root}/after")
  %w[before after].each do |side|
    counts, answers = RenameCounts.count("#{root}/rename-#{side}", "#{root}/editor-#{side}", original)
    rows[side] = counts.merge(comparison:)
    original ||= answers
  end
  safe, guarded = RenameCounts.count("#{root}/rename-after", "#{root}/editor-safe", original)
  rows["keywords"] = safe
  candidate, current = RenameCounts.count("#{root}/rename-after", "#{root}/editor-subject", original)
  candidate["from_keywords"] = current.map { |k, v| [guarded.fetch(k), v].join(" to ") }.tally
  rows["subject"] = candidate
  File.write(output, JSON.pretty_generate(rows))
end
