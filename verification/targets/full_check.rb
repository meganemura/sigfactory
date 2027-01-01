# frozen_string_literal: true

# Keep every diagnostic for grading in the job artifact, and for the
# check KPI (numbers.rb, with the ledger of ledger.rb). It turns both
# switches on in the copy, so run it last: the other measurements never
# read these types.
#
#   ruby verification/targets/full_check.rb <app> <revision> <output> [--tests]
#
# With --tests it turns check_tests on too and keeps only the places in
# test/ and spec/, for the tests' own KPI: their lines are not graded yet,
# so they stay out of the app's count.
#
# Without --tests it also times sigfactory's own commands ("times"), as a
# person waits for them: the boot and the first rbs with no cache of an
# earlier run, rbs once more with nothing changed, and check.
require "fileutils"
require "json"
require "open3"
require_relative "check_counts"

module FullCheck
  SWITCHES = %w[infer_types check_templates].freeze
  TESTS = %r{\A(test|spec)/}
  # What an earlier run leaves for the next one to start from. Each command
  # writes its own again.
  KEPT = %w[.sigfactory/cache .sigfactory/results.json].freeze

  def self.timed(times, name)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield.tap { times[name] = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(1) }
  end

  def self.run(app, revision, output, tests: false)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    switches = tests ? [*SWITCHES, "check_tests"] : SWITCHES
    config = File.join(app, "config/sigfactory.rb")
    File.open(config, "a") { |file| file.puts "", *switches.map { "Sigfactory.#{_1} = true" } }
    env = { "SIGFACTORY_CHECKER" => "scarp", "BUNDLE_LOCKFILE" => nil, "BUNDLE_GEMFILE" => nil }
    times = {}
    quiet = ->(command) { system(env, "bundle", "exec", "sigfactory", command, chdir: app, out: File::NULL, exception: true) }
    KEPT.each { FileUtils.rm_rf(File.join(app, _1)) } unless tests
    timed(times, "facts_seconds") { quiet.("facts") }
    facts = JSON.parse(File.read(File.join(app, ".sigfactory/facts.json")))
    settings = facts.slice(*switches)
    raise "Expected every switch on" unless settings.size == switches.size && settings.values.all?(true)

    timed(times, "rbs_cold_seconds") { quiet.("rbs") }
    timed(times, "rbs_warm_seconds") { quiet.("rbs") } unless tests
    text, status = timed(times, "check_seconds") do
      Open3.capture2(env, "bundle", "exec", "sigfactory", "check", "--json", "--no-baseline", "--frozen", chdir: app)
    end
    rows = text.lines.map { JSON.parse(_1) }
    raise "Incomplete check" unless status.exitstatus == (rows.empty? ? 0 : 1)

    rows.each { |row| %w[path line column id message].each { row.fetch(_1) } }
    rows = in_tests(rows) if tests
    seconds = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round
    report = settings.merge("checker" => "scarp", "target_commit" => revision, "seconds" => seconds, "check" => CheckCounts.count(rows), "diagnostics" => rows)
    report["times"] = times unless tests
    File.write(output, JSON.generate(report) + "\n")
    # Keep the evidence even when the next step cannot use the result.
    raise "No checked diagnostics" if CheckCounts.stopped?(rows)
  end

  # The places in test/ and spec/. A place folded into a first read
  # outside them becomes the first read of its own group, so each group
  # the tests keep still has one.
  def self.in_tests(rows)
    kept = rows.select { TESTS.match?(_1.fetch("path")) }
    ids = kept.filter_map { _1["finding_id"] }
    kept.map do |row|
      first = row["folded_into"]
      next row if first.nil? || ids.include?(first)

      ids << first
      row.except("folded_into").merge("finding_id" => first)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.dup
  tests = !args.delete("--tests").nil?
  abort "usage: full_check.rb <app> <revision> <output> [--tests]" unless args.size == 3
  FullCheck.run(*args, tests:)
end
