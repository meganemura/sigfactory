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

  def summarize(rows, gamma, seconds, line_premises: false)
    %w[ivar result].map do |rule|
      items = rows.select { _1.rule == rule }
      positive = items.select(&:derived)
      dependencies = positive.map do |item|
        next "checker" unless item.sites.empty?

        item.hypotheses.empty? ? "none" : "named"
      end
      { rule:, gamma:, line_premises:, assumed_lines: items.flat_map(&:hypotheses).uniq.count { _1.start_with?("H_line_preserves_types:") }, total: items.size, derived: positive.size, reasons: items.map(&:reason).tally,
        dependencies: dependencies.tally, comparison_seconds_for_both_rules: seconds }
    end
  end

  def run(mode)
    events = []
    unreadable = []
    captured = []
    hook = Module.new do
      define_method(:collect) do |variables, methods, texts|
        if mode == "off"
          events << { skipped: true }
          next []
        end
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        rows = super(variables, methods, texts)
        events.concat MeasureDerived.summarize(rows, [], Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
        if mode == "matrix"
          rails_generated, site_types = captured.fetch(0)
          named = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
          unreadable << Unreadable.count(texts)
          unreadable << Unreadable.count(texts, hypotheses: named, rails_generated:)
          [[], named, named + ["H_checker_site"]].product([false, true]).drop(1).each do |gamma, line_premises|
            started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
            sites = gamma.include?("H_checker_site") ? MeasureDerived.sites_for(texts, site_types) : {}
            conditional = super(variables, methods, texts, hypotheses: gamma, rails_generated:, sites:, line_premises:)
            events.concat MeasureDerived.summarize(conditional, gamma, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, line_premises:)
          end
        end
        rows
      end
    end
    Sigfactory::CoreObservations.singleton_class.prepend(hook)
    if mode == "matrix"
      ENV["SIGFACTORY_CORE_RESULTS"] = "1"
      Sigfactory::CoreResults.singleton_class.define_method(:gate) do |methods, _texts, rails_generated:, site_types:, **_options|
        captured << [rails_generated, site_types]
        methods
      end
    end
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status = Sigfactory::CLI.new.run(["rbs"])
    duration = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    abort "rbs failed" unless status.zero?
    abort "Unexpected comparison count" unless events.size == { "off" => 1, "on" => 2, "matrix" => 12 }.fetch(mode)
    warn JSON.generate(mode:, rbs_seconds: duration, unreadable:, events:)
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Expected on, off or matrix" unless ARGV.size == 1 && %w[on off matrix].include?(ARGV.first)
  abort "Unset the legacy gate switches" if %w[SIGFACTORY_CORE_IVAR SIGFACTORY_CORE_RESULTS].any? { ENV[_1] == "1" }
  MeasureDerived.run(ARGV.first)
end
