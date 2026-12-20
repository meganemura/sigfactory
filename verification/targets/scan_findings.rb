# frozen_string_literal: true

require_relative "check_finding"

module ScanFindings
  module_function

  def replay(root, rows)
    general = rows.is_a?(Hash)
    if general
      raise "unexpected scan format" unless rows.size == 1
      general = { "general" => true, "sequence" => :sequence, "readers" => :readers }.fetch(rows.keys.first)
      rows = rows.values.first
    end
    sites = FindingCandidates.scan(root, general: general)
    raise "stale or incomplete scan" unless rows.map { _1.fetch("site") } == sites

    findings = []
    skipped = []
    rows.each do |row|
      site = row.fetch("site")
      key = site.fetch("key")
      location = "#{site.fetch("file")}:#{site.fetch("line")}"
      unless (data = row["evidence"])
        reason = if row["lookup"] && CheckFinding.lookup(row).any?
                   "lookup not proven absent"
                 else
                   row["error"] || "unsupported receiver"
                 end
        skipped << { key: key, location: location, reason: reason }
        next
      end
      raise "mismatched observation" unless data.fetch("site") == site && data.fetch("digest") == site.fetch("digest")
      result = CheckFinding.check(site.fetch("arg"), site.fetch("outer", "File.join"), site.fetch("line"), site["prefix"], data, steps: site["steps"], readers: site["readers"])
      findings << result.merge(key: key, location: location)
    end
    { candidates: sites.size, findings: findings, skipped: skipped }
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ScanFindings.replay(ARGV.fetch(0), JSON.load_file(ARGV.fetch(1))))
end
