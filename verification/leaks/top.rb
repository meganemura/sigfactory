# frozen_string_literal: true

# Read a saved assumed --leaks --json or assumed --roots --json report.
# Do not mix reports. The line numbers refer to the original JSON stream.
require "json"

module Top
  def self.rank(input)
    groups = {}
    mode = nil
    input.each_line.with_index(1) do |line, number|
      row = JSON.parse(line)
      current = row.key?("what") ? :leaks : :roots
      mode ||= current
      raise ArgumentError, "mixed reports at line #{number}" unless mode == current

      if mode == :roots
        count = row.fetch("count")
        raise ArgumentError, "invalid count" unless count.nil? || (Integer === count && count >= 0)
        groups[number] = { count:, status: row.fetch("status"), site: row.fetch("site"), premise: row.fetch("premise"), lines: [number] }
      else
        subject = row.fetch("subject")
        site = row["at"] || subject
        key = [row.fetch("kind"), site, row.fetch("what")]
        group = groups[key] ||= { status: key.first == "unread" ? "unknown" : "open", site:, premise: key.last, lines: [], subjects: {} }
        group[:lines] << number
        group[:subjects][subject] = true
      end
    end
    groups.values.each do |group|
      group[:count] = group.delete(:subjects).size if group.key?(:subjects)
    end.sort_by { |group| [-(group[:count] || -1), group[:lines].first] }
  end

  def self.show(input, output, diagnostics)
    groups = rank(input)
    selected = groups.reject { _1[:status] == "reviewed" }.first(5)
    selected.each { output.puts JSON.generate(_1) }
    diagnostics.puts "#{groups.sum { _1[:lines].size }} input rows, #{selected.size} shown of #{groups.size} groups, #{groups.count { _1[:count].nil? }} with unknown count, #{groups.count { _1[:status] == "reviewed" }} reviewed. Keep the full report."
  end
end

Top.show(ARGF, $stdout, $stderr) if $PROGRAM_NAME == __FILE__
