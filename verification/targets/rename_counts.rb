# frozen_string_literal: true

# Compare the same definitions on the same checked tree with several editors.
# Keep decisions per method only on the disposable runner.
require_relative "renamable"

module RenameCounts
  def self.state(answer)
    return "missing" if answer.renamable.nil?
    return "fixed" if Refusals.fixed?(answer)
    return "refused" unless answer.renamable
    return "gems" if answer.assumptions.any? { _1["reason"].start_with?(Renamable::ON_GEMS) }

    "allowed"
  end

  def self.count(run, directory, previous = nil)
    answers = Renamable.read_answers(run, directory)
    stats = Renamable.count(answers)
    now = answers.to_h { [_1.target, state(_1)] }
    raise "duplicated or incomplete results" unless now.size == answers.size && stats.fetch("tydy_failed").zero?
    first = previous || now
    raise "different questions" unless first.keys.sort == now.keys.sort

    counts = stats.slice("asked", "fixed_names", "free_renamable", "renamable", "renamable_with_other_assumptions", "renamable_on_gems", "tydy_failed")
    counts["changes"] = now.map { |k, v| [first.fetch(k), v].join(" to ") }.tally
    counts["scope_cases"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused" && a.blockers.any? { _1["reason"].start_with?("scope defines ") }
      next "other blockers" if a.blockers.any? { !_1["reason"].start_with?("scope defines ") }

      a.target.include?("#") ? "instance" : "class"
    end.tally
    counts["nil_cases"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"
      next unless a.blockers.all? { |r| r.fetch("reason").match?(/could not resolve .*nil/) }

      a.blockers.map do |r|
        case r["fix"]
        when /may make nil answer/ then "wider mixin"
        else "other"
        end
      end.uniq.sort.join(" + ")
    end.tally
    counts["all_blockers"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"

      a.causes.map do |row, source|
        case row.fetch("reason")
        when /the receiver is untyped/ then Renamable.kind_of(source)
        when /could not resolve/ then "unresolved"
        else Refusals.kind(row.fetch("reason"))
        end
      end.uniq.sort.join(" + ")
    end.tally
    counts["analysis"] = JSON.parse(File.read(File.join(directory, "counts.json")))
    counts["nil_sources"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused" && a.blockers.all? { _1["reason"].match?(/could not resolve .*nil/) }
      a.blockers.map do |r|
        point = r["fix"].to_s.split(" may make nil answer", 2).first.to_s
        next "none" unless point.match?(/:\d+\z/)
        path = point.sub(/:\d+\z/, "")
        next "script" if File.extname(path).empty?
        next "task" if path.end_with?(".rake")
        next "hidden" if path.start_with?(".")
        "ordinary"
      end.uniq.sort.join(" + ")
    end.tally
    [counts, now]
  end
end

if $PROGRAM_NAME == __FILE__
  run, file, *paths = ARGV
  base = nil
  rows = {}
  paths.each do |path|
    counts, answers = RenameCounts.count(run, path, base)
    rows[File.basename(path)] = counts
    base ||= answers
  end
  File.write(file, JSON.pretty_generate(rows))
end
