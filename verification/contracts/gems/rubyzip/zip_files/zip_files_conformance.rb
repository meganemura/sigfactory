# frozen_string_literal: true

# Opens archives of its own with the locked rubyzip, with a block and
# without one, and hands the contract what each call ended with.

require_relative "../../../conformance"

Contracts::Conformance.run("zip_files", on: :archives, dependencies_of: %w[rubyzip]) do |check|
  require "zip"
  require "tmpdir"
  ending = lambda do |&call|
    value = check.observing(&call)
    case value
    when Zip::File then "archive"
    when :given then "given"
    else "other"
    end
  rescue Zip::Error
    "raised"
  end
  Dir.mktmpdir do |folder|
    path = File.join(folder, "shelf.zip")
    damaged = File.join(folder, "damaged.zip")
    File.write(damaged, "no archive")
    ends = {}
    ends["made"] = ending.call { Zip::File.open(path, create: true).tap(&:close) }
    ends["read"] = ending.call { Zip::File.open(path).tap(&:close) }
    ends["missing"] = ending.call { Zip::File.open(File.join(folder, "none.zip")) }
    ends["damaged"] = ending.call { Zip::File.open(damaged) }
    ends["block"] = ending.call { Zip::File.open(path) { |_zip| :given } }
    ends["block_takes"] = ending.call { Zip::File.open(path) { |zip| zip } }
    check.saw(ends:)
  end
end
