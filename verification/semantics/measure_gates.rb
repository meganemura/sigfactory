# frozen_string_literal: true

# Run from a reflected project in the tool's bundle. Observe both research
# gates without letting either withdraw a type or change the next round.
require_relative "../../lib/sigfactory"
require_relative "../../lib/sigfactory/core_results"

module MeasureGates
  OBSERVED = []
  FAILED = []

  def gate(rows, texts, **options)
    OBSERVED << name
    if rows.none? { |row| row.type && row.type != "untyped" }
      warn JSON.generate(gate: name, total: 0, skipped: "no typed decisions")
      return rows
    end
    named = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
    [[], named, named + ["H_checker_site"]].each do |hypotheses|
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      used = {}
      checked = super(rows, texts, **options, hypotheses: hypotheses, used_hypotheses: used)
      seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
      raise "Gate changed the row count" unless checked.size == rows.size

      counts = rows.zip(checked).filter_map do |before, after|
        next if before.type.nil? || before.type == "untyped"
        next after.reason.sub(/Lean type .* differs from rounds .*/, "type mismatch") unless after.type

        key = if self == Sigfactory::CoreIvar
                "v:#{before.owner}@#{before.name.delete_prefix("@")}"
              else
                "m:#{before.owner}##{before.name}"
              end
        premises = used.fetch(key, [])
        next "kept_without_named" if premises.empty?

        premises.include?("hypothesis:H_checker_site") ? "kept_with_site" : "kept_with_other_named"
      end.tally
      FAILED << name if counts.keys.any? { _1.match?(/: checker (failed|unavailable)/) }
      warn JSON.generate(gate: name, hypotheses: hypotheses, total: counts.values.sum, counts: counts, seconds: seconds)
    end
    rows
  end
end

ENV["SIGFACTORY_CORE_CHECKER"] = File.expand_path("../../bin/core-ruby-ivar-gate", __dir__)
ENV["SIGFACTORY_CORE_IVAR"] = ENV["SIGFACTORY_CORE_RESULTS"] = "1"
[Sigfactory::CoreIvar, Sigfactory::CoreResults].each { _1.singleton_class.prepend(MeasureGates) }
started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
status = Sigfactory::CLI.new.run(["rbs"])
warn JSON.generate(rbs_seconds: Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
exit status unless status.zero?

expected = [Sigfactory::CoreIvar.name, Sigfactory::CoreResults.name]
abort "Expected one pass of each gate. Use a fresh copy with inference enabled." unless MeasureGates::OBSERVED.sort == expected.sort
abort "External checker failed. Discard these measurements." unless MeasureGates::FAILED.empty?
