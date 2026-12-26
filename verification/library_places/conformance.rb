# frozen_string_literal: true

# Holds what RBS declares of the arguments of Ruby's own methods to the
# methods themselves, on the Ruby that runs this:
#   ruby verification/library_places/conformance.rb candidates.json > rows-4.1.json
# Ruby's methods are C, so there is no body to review. Each is called with
# every value of samples.rb at each place, on several receivers, with and
# without a block, and the names of the values that came back are written.
# rows.rb says from that what a method asks. This is observation and no
# proof: a new way through a method is a new sample.
#
# Each method is tried in a process of its own with little memory and time,
# since some of the calls never end.

require "json"
require "timeout"
require "tmpdir"
require_relative "samples"

SECONDS = 60
MEMORY = 3 << 30
# How long one call may run, and what ends one that does not stop.
CALL = 0.2
Endless = Class.new(Exception)
# What another argument is where a method may stop early.
EDGES = [nil, false, true, 0, -1, 100, -100, "", "zz", :zz, 1.5, [], [1], {}, 0..1, 5, "/tmp", "/", "jan", "r", "UTF-8"].freeze

# By the shape of the call, which is how many arguments it has and whether a
# block ("2&"), the names of the values that came back from the place in some
# call, and whether none raised in a call that another value came back from.
def tried(row, place)
  endless = Set.new
  found = Hash.new { |shapes, shape| shapes[shape] = [[], []] }
  row["calls"].each do |types|
    next unless place < types.size

    others = types.map { Samples.filler(_1) }
    others[place] = [nil]
    next if others.any?(&:empty?)

    fills = others.first.product(*others.drop(1)).first(60)
    # Another argument may end the call before the value is read, as nil
    # and a place past the end do in `"".rindex(value, -1)`.
    fills += others.each_index.reject { _1 == place }.flat_map { |at| EDGES.map { |edge| fills.first.dup.tap { _1[at] = edge } } }
    Samples.receivers(row["owner"], row["singleton"]).product(fills, [nil, proc { |*| 1 }]) do |receiver, fill, block|
      ways = Samples::VALUES.map do |name, value|
        next [name, true] if endless.include?(name)

        arguments = fill.map { _1.is_a?(String) ? +_1 : _1 }
        arguments[place] = value.call
        on = receiver.call
        Timeout.timeout(CALL, Endless) { row["method"] == "initialize" ? on.__send__(:initialize, *arguments, &block) : on.public_send(row["method"], *arguments, &block) }
        [name, true]
      rescue Endless
        # The method took the value and works on it, as Set#| does on `1..`.
        endless << name
        [name, true]
      rescue Errno::EMFILE
        # The samples that open a file are closed when they are collected,
        # and this says nothing of the value.
        GC.start
        retry
      rescue StandardError, NotImplementedError, SystemStackError, NoMemoryError
        [name, false]
      end
      came, not_back = ways.partition(&:last)
      back, raised = found["#{types.size}#{"&" if block}"]
      back.concat(came.map(&:first)).uniq!
      raised.concat(not_back.map(&:first)).uniq! unless came.empty?
    end
  end
  found.transform_values { |back, raised| { back:, all: raised.empty? && !back.empty? } }
end

def rows_of(row)
  row["calls"].map(&:size).max.times.map do |place|
    { method: row["name"], place:, shapes: tried(row, place) }
  end
end

# What the block gives in a process of its own, nil where it did not end.
def apart(folder)
  reader, writer = IO.pipe
  child = fork do
    reader.close
    Process.setrlimit(:AS, MEMORY)
    [$stdin, $stdout, $stderr].each { _1.reopen(File::NULL, "r+") }
    Dir.chdir(folder)
    File.write("sample", "ab\ncd\n")
    writer.write(JSON.generate(yield))
    writer.close
    exit!(0)
  end
  writer.close
  text = Timeout.timeout(SECONDS) { reader.read }
  text.empty? ? nil : JSON.parse(text)
rescue Timeout::Error
  Process.kill(:KILL, child)
  nil
ensure
  reader&.close
  Process.wait(child) if child
end

jobs = Queue.new
JSON.parse(File.read(ARGV.fetch(0))).each { jobs << _1 }
jobs.close
rows, lost, folder = Queue.new, Queue.new, Dir.mktmpdir
Array.new(4) do
  Thread.new do
    while (row = jobs.pop)
      found = apart(folder) { rows_of(row) }
      found ? found.each { rows << _1 } : lost << row["name"]
    end
  end
end.each(&:join)
FileUtils.remove_entry(folder)
puts JSON.pretty_generate(ruby: RUBY_VERSION, lost: Array.new(lost.size) { lost.pop }.sort, rows: Array.new(rows.size) { rows.pop }.sort_by { [_1["method"], _1["place"]] })
