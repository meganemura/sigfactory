# frozen_string_literal: true

# Adds the Pages samples of one build to generation.jsonl in a checkout of
# the targets branch, so the page can draw them over time:
#   ruby verification/metrics/keep_samples.rb <folder> <samples>
# The samples' own artifacts expire after a week. The file is never
# trimmed: one line for an app at a sigfactory commit, with the counts
# with inference off, with it on, and with every finished form of a type
# on. Older lines have "interfaces" too, from when inference wrote none
# without a switch. A sample of the same app and commit takes the place of
# the line before it, since it measured the same code again.
#
# The lines name the settings and not "default", which can change. A
# sample whose later part failed has no "on" or "forms", and an
# app with no sample has no line: nothing is written as 0. It writes only
# into the folder and never commits: keep_samples.sh does.

require "json"
require "time"

module KeepSamples
  HISTORY = "generation.jsonl"
  APPS = %w[lobsters codetriage campfire writebook].freeze
  COUNTS = %w[results parameters ivars total calls].freeze
  SETTINGS = { "off" => "default", "on" => "body", "interfaces" => "interfaces", "forms" => "forms" }.freeze

  def self.keep(folder, samples)
    added = APPS.filter_map do |app|
      file = File.join(samples, "#{app}.json")
      line(app, JSON.parse(File.read(file))) if File.file?(file)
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
    SETTINGS.each do |setting, key|
      found = sample[key] or next
      row[setting] = COUNTS.to_h { |name| [name, found.fetch(name).slice("typed", "interface", "void", "total").transform_values { |n| Integer(n) }] }
      row[setting]["partial"] = found["partial"] ? true : false
    end
    row
  end

  def self.commit(text) = text.to_s.match?(/\A\h{40}\z/) ? text : raise(ArgumentError, "not a commit: #{text.inspect}")
end

KeepSamples.keep(*ARGV) if $PROGRAM_NAME == __FILE__
