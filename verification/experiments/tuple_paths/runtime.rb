# frozen_string_literal: true

require "stringio"
require_relative "../../../lib/sigfactory"

class MemoryWorkspace
  attr_accessor :unbootable
  attr_reader :saved

  def rails? = false
  def migrations_after = nil

  def write_baseline(shelf)
    @saved = shelf
    "baseline"
  end
end

def check_samples(predictions)
  tags = { Integer => "int", Array => "array", String => "str", Hash => "hash" }
  project_type = Struct.new(:missing_collection, :checked_files) do
    def read_libraries(names) = names
  end
  row_type = Struct.new(:path, :line, :id, :message)
  claim_type = Struct.new(:owner, :singleton, :name)
  workspace = MemoryWorkspace.new
  cli = Sigfactory::CLI.allocate
  cli.instance_variable_set(:@workspace, workspace)
  cli.instance_variable_set(:@err, StringIO.new)
  def cli.diagnose(*) = []

  counts = Hash.new(0)
  observe = lambda do |name, type, *args|
    result = cli.send(name, *args)
    raise name.to_s unless result.instance_of?(type)
    raise name.to_s unless predictions.fetch(name.to_s).include?(tags.fetch(type))

    counts[name] += 1
    result
  end

  [nil, "unavailable"].each do |reason|
    workspace.unbootable = reason
    raise unless observe.call(:allow, Integer) == (reason ? 1 : 0)
  end
  raise unless observe.call(:usage, Integer) == 2
  [nil, "absent"].each do |missing|
    project = project_type.new(missing, [])
    raise unless observe.call(:asked_of, Hash, project)[:libraries] == missing.nil?
  end
  pair = observe.call(:shelve, Array, nil, nil, [], [])
  raise unless pair.size == 2 && workspace.saved

  ["", "basket.rb", "果実.rb"].each do |path|
    observe.call(:unanswered, String, path, "error")
    row = row_type.new(path, 1, "id", "message")
    raise unless observe.call(:told_as, Array, row) == row.to_a
  end
  [0, 1, 2].each { |n| observe.call(:count, String, n, "row") }
  ["Shop", "::Shop"].product([true, false]).each do |owner, singleton|
    observe.call(:claimed, String, claim_type.new(owner, singleton, "fruit"))
  end
  raise unless counts.keys.map(&:to_s).sort == predictions.keys.sort
  p counts
end
