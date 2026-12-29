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
    counts["stubs"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused" && a.blockers.any? { _1["reason"].start_with?("receive(") }

      a.blockers.all? { _1["reason"].start_with?("receive(") } ? "only" : "also"
    end.tally
    folder = Renamable.compiled_templates(run)
    if folder
      files = JSON.parse(File.read(File.join(folder, "calls.json"))).fetch("files")
      counts["mock_calls"] = files.flat_map { _1.fetch("calls") }.filter_map do |call|
        next unless call["kind"] == "typed"

        Array(call["method_decls"]).first if Array(call["method_decls"]).first.to_s.match?(/\A::RSpec::Mocks::(?:ExampleMethods#(?:receive|allow|allow_any_instance_of)|(?:AnyInstance)?AllowanceTarget#to|Matchers::Receive#and_return)\z/)
      end.tally
    end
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
