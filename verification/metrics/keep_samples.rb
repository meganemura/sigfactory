# frozen_string_literal: true

# Adds the samples of one run to generation.jsonl in a checkout of the
# targets branch, which is all the page draws them from:
#   ruby verification/metrics/keep_samples.rb <folder> <samples>
# The samples' own artifacts expire after a week. The file is never
# trimmed: one line for an app at a sigfactory commit, with the counts
# with inference off, with it on, and with every finished form of a type
# on, the versions, and what the commands cost. Older lines have no versions
# and no cost, and some have "interfaces" too, from when inference wrote
# none without a switch. A sample of the same app and commit takes the place of
# the line before it, since it measured the same code again.
#
# The lines name the settings and not "default", which can change. A
# sample whose later part failed has no "on" or "forms", and an
# app with no sample has no line: nothing is written as 0. It writes only
# into the folder and never commits: keep_samples.sh does.

require "json"
require "time"
require_relative "test_call_counts"
require_relative "value_counts"

module KeepSamples
  HISTORY = "generation.jsonl"
  APPS = %w[lobsters codetriage campfire writebook].freeze
  COUNTS = %w[results parameters ivars total calls].freeze
  VERSIONS = %w[ruby rails rbs scarp steep].freeze
  FLAG = /\A--[a-z]+(-[a-z]+)*\z/
  SETTINGS = { "off" => "default", "on" => "body", "interfaces" => "interfaces", "forms" => "forms" }.freeze

  # A retry can download artifacts from an earlier attempt. Only the first
  # attempt identifies one measurement unambiguously. Never trust the app
  # artifact to supply this identifier.
  def self.keep(folder, samples, run_id: ENV["GITHUB_RUN_ID"], attempt: ENV["GITHUB_RUN_ATTEMPT"])
    added = APPS.filter_map do |app|
      file = File.join(samples, "#{app}.json")
      next unless File.file?(file)

      row = line(app, JSON.parse(File.read(file)))
      row["sample_run"] = run_id if attempt == "1" && run_id&.match?(/\A[1-9]\d*\z/)
      row
    end
    path = File.join(folder, HISTORY)
    kept = File.file?(path) ? File.readlines(path).map { JSON.parse(_1) } : []
    rows = (kept + added).to_h { [_1.values_at("target", "sha"), _1] }.values
    rows.sort_by! { _1.values_at("at", "target") }
    File.write(path, rows.map { "#{JSON.generate(_1)}\n" }.join)
    rows
  end

  # Only the fields the page reads, each checked: the sample was written by
  # a job that ran the app's own code. "interface" counts what is known
  # only by the methods it needs, which "typed" leaves out, and "void" the
  # results in "typed" that no caller reads; a sample from before one was
  # counted has no such key.
  def self.line(app, sample)
    row = { "target" => app, "at" => Time.iso8601(sample.fetch("at")).utc.iso8601,
            "sha" => commit(sample.fetch("sha")), "pin" => commit(sample.fetch("pin")), "files" => Integer(sample.fetch("files")) }
    row["patch"] = patch(sample["patch"]) if sample["patch"]
    versions = sample.fetch("versions", {}).slice(*VERSIONS).select { |_, version| version.to_s.match?(/\A[0-9][0-9A-Za-z.]*\z/) }
    row["versions"] = versions unless versions.empty?
    # The flags of scarp that "forms" ran with, on top of what sigfactory
    # passes to every user. An empty list says that there were none.
    row["scarp_flags"] = sample["scarp_flags"].grep(FLAG).sort if sample["scarp_flags"]
    row["init_cost"] = cost(sample["init_cost"]) if sample["init_cost"]
    row["test_calls"] = TestCallCounts.extract(sample["test_calls"]) if sample["test_calls"]
    if sample.key?("value_coverage")
      row["value_coverage"] = ValueCounts.extract(sample.fetch("value_coverage")).merge(
        "infer_types" => true, "check_tests" => true, "measured_at" => Time.iso8601(sample.fetch("value_measured_at")).utc.iso8601
      )
    end
    SETTINGS.each do |setting, key|
      found = sample[key] or next
      row[setting] = COUNTS.to_h { |name| [name, found.fetch(name).slice("typed", "interface", "void", "total").transform_values { |n| Integer(n) }] }
      row[setting]["partial"] = found["partial"] ? true : false
      row[setting]["value_coverage"] = ValueCounts.extract(found.fetch("value_coverage")) if found.key?("value_coverage")
      row[setting]["stats_cost"] = cost(found["stats_cost"]) if found["stats_cost"]
    end
    row
  end

  def self.cost(found) = { "seconds" => Float(found.fetch("seconds")), "peak_kib" => Integer(found.fetch("peak_kib")) }

  def self.patch(text) = text.to_s.match?(/\A\h{12}\z/) ? text : raise(ArgumentError, "not a patch's digest: #{text.inspect}")

  def self.commit(text) = text.to_s.match?(/\A\h{40}\z/) ? text : raise(ArgumentError, "not a commit: #{text.inspect}")
end

KeepSamples.keep(*ARGV) if $PROGRAM_NAME == __FILE__
