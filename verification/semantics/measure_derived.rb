# frozen_string_literal: true

# Run on separate, identical project copies. The matrix reuses one inference
# result for all settings and is never a timing control.
require_relative "../../lib/sigfactory"
require_relative "unreadable"

module MeasureDerived
  extend self

  def sites_for(texts, raw)
    offsets = {}
    offset = 0
    texts.keys.sort.each do |path|
      offsets[path] = offset
      offset += texts.fetch(path).count("\n") + 1
    end
    raw.each_with_object({}) do |(key, type), mapped|
      location, _, name = key.rpartition(":")
      path, _, line = location.rpartition(":")
      next unless offsets.key?(path) && line.match?(/\A[1-9][0-9]*\z/)
      next if line.to_i > texts.fetch(path).count("\n") + 1

      mapped["#{offsets.fetch(path) + line.to_i}:#{name}"] = [key, type]
    end
  end

  def summarize(rows, gamma, seconds)
    %w[ivar result].map do |rule|
      items = rows.select { _1.rule == rule }
      positive = items.select(&:derived)
      dependencies = positive.map do |item|
        next "checker" unless item.sites.empty?

        item.hypotheses.empty? ? "none" : "named"
      end
      { rule:, gamma:, total: items.size, derived: positive.size, reasons: items.map(&:reason).tally,
        dependencies: dependencies.tally, comparison_seconds_for_both_rules: seconds }
    end
  end

  def run(mode)
    events = []
    unreadable = []
    hook = Module.new do
      define_method(:collect) do |variables, methods, texts|
        if mode == "off"
          events << { skipped: true }
          next []
        end
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        rows = super(variables, methods, texts)
        events.concat MeasureDerived.summarize(rows, [], Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
        rows
      end
    end
    Sigfactory::CoreObservations.singleton_class.prepend(hook)
    if mode == "matrix"
      ENV["SIGFACTORY_CORE_IVAR"] = ENV["SIGFACTORY_CORE_RESULTS"] = "1"
      captured = []
      Sigfactory::CoreIvar.singleton_class.define_method(:gate) do |variables, _texts, **_options|
        captured << variables
        variables
      end
      Sigfactory::CoreResults.singleton_class.define_method(:gate) do |methods, texts, rails_generated:, site_types:, **_options|
        named = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
        unreadable << Unreadable.count(texts)
        unreadable << Unreadable.count(texts, hypotheses: named, rails_generated:)
        [named, named + ["H_checker_site"]].each do |gamma|
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          sites = gamma.include?("H_checker_site") ? MeasureDerived.sites_for(texts, site_types) : {}
          # Call the original entry to avoid counting the matrix as another default pass.
          rows = Sigfactory::CoreObservations.method(:collect).super_method.call(
            captured.fetch(0), methods, texts, hypotheses: gamma, rails_generated:, sites:
          )
          events.concat MeasureDerived.summarize(rows, gamma, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
        end
        methods
      end
    end
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status = Sigfactory::CLI.new.run(["rbs"])
    duration = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    abort "rbs failed" unless status.zero?
    abort "Unexpected comparison count" unless events.size == { "off" => 1, "on" => 2, "matrix" => 6 }.fetch(mode)
    warn JSON.generate(mode:, rbs_seconds: duration, unreadable:, events:)
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Expected on, off or matrix" unless ARGV.size == 1 && %w[on off matrix].include?(ARGV.first)
  abort "Unset the legacy gate switches" if %w[SIGFACTORY_CORE_IVAR SIGFACTORY_CORE_RESULTS].any? { ENV[_1] == "1" }
  MeasureDerived.run(ARGV.first)
end
