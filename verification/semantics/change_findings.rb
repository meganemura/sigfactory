# frozen_string_literal: true

require "json"

# Compare snapshots of the same files at stable line numbers. Keep
# diagnostics and premises separate even if they share a location.
module ChangeFindings
  extend self

  def snapshot(check, assumed)
    rows = { diagnostics: check, test_risks: assumed.select do |row|
      row["path"]&.start_with?("test/", "spec/") && row["id"] == "Ruby::NoMethod"
    end }
    raise "incomplete check" if (check + assumed).any? { _1["id"] == "Sigfactory::NotChecked" }

    rows.transform_values do |items|
      items.map do |item|
        item.fetch_values("path", "line", "column", "id", "message")
        item.slice("path", "line", "column", "id", "message", "severity")
      end
    end
  end

  def changes(before, after)
    after.to_h do |channel, rows|
      remaining = before.fetch(channel).tally
      added = rows.reject do |row|
        next false unless remaining.fetch(row, 0).positive?

        remaining[row] -= 1
        true
      end
      [channel, { added:, removed: remaining.flat_map { |row, count| [row] * count } }]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Expected before-check before-assumed after-check after-assumed JSONL files" unless ARGV.size == 4
  snapshots = ARGV.each_slice(2).map do |paths|
    ChangeFindings.snapshot(*paths.map { |path| File.readlines(path).map { JSON.parse(_1) } })
  end
  puts JSON.pretty_generate(ChangeFindings.changes(*snapshots))
end
