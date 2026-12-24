# frozen_string_literal: true

require "etc"

# Runs the tests in several processes of one machine and reports them as one
# run (bin/test). Most tests compute in Ruby, where threads only take turns.
#
# The processes are forks made after every test file is loaded, and each
# takes the next test when it is done with one. Hands dealt ahead by the
# times of an earlier run left a process with 640 s of tests beside one with
# 430 s, since the times were a day old. The slow tests still go first, so
# no process ends the run alone with one. The parent runs no test: it gives
# each result to Minitest's own reporters, so the options, the seed, and the
# summary are those of a run in one process.
module Spread
  # Each number a process takes from the queue has this many bytes. A read of
  # so few from a pipe is never cut in two.
  ENTRY = 4

  class << self
    # How long each test took in an earlier run, by "Class#test", the tests
    # another machine runs left out, and what this run took.
    attr_accessor :known, :apart, :took
  end
  self.known = {}
  self.apart = Set.new
  self.took = {}

  # What a test costs that no earlier run names, as most of the fast ones.
  USUAL = 0.3

  def self.processes = Integer(ENV.fetch("SIGFACTORY_TEST_PROCESSES", Etc.nprocessors))

  # The tests that the other machines run, of so many that share the suite.
  # The slowest go first, each to the machine with the least to do so far, and
  # the order of the names settles a tie, so every machine deals the same
  # hands and the parts cover every test once.
  def self.deal(names, index, machines)
    loads = Array.new(machines, 0.0)
    names.sort_by { |name| [-known.fetch(name, USUAL), name] }.reject do |name|
      lightest = loads.index(loads.min) or raise
      loads[lightest] += known.fetch(name, USUAL)
      lightest == index
    end.to_set
  end

  def run_all_suites(reporter, options)
    tests = Minitest::Runnable.runnables.shuffle.flat_map { |suite| suite.filter_runnable_methods(options).map { [suite, _1] } }
    tests = tests.reject { Spread.apart.include?(_1.join("#")) }.sort_by.with_index { |test, place| [-Spread.known.fetch(test.join("#"), USUAL), place] }
    # One process runs in this one, as a debugger needs.
    count = [Spread.processes, tests.size].min
    return tests.each { |suite, name| record(suite, name, suite.new(name).run, reporter) } if count < 2

    queue, entries = IO.pipe(binmode: true)
    workers = Array.new(count) { start(tests, queue, entries) }
    queue.close
    # Written by a thread: a pipe takes only so much before someone reads it.
    writer = Thread.new do
      tests.each_index { entries.write([_1].pack("N")) }
    rescue Errno::EPIPE
      nil # Every process is gone. The tests with no result are named below.
    ensure
      entries.close
    end

    lock = Mutex.new
    missing = tests.each_index.to_a
    workers.map do |pid, results|
      Thread.new do
        until results.eof?
          index, result = Marshal.load(results)
          lock.synchronize do
            missing.delete(index)
            record(*tests.fetch(index), result, reporter)
          end
        end
        Process.wait(pid)
      end
    end.each(&:join)
    writer.join
    # A process that dies takes its test with it, and a run must not pass
    # without one.
    abort "No result from #{missing.map { tests.fetch(_1).join("#") }.join(", ")}" unless missing.empty?
  end

  private

  def record(suite, name, result, reporter)
    Spread.took["#{suite}##{name}"] = result.time.round(2)
    reporter.prerecord(suite, name)
    reporter.record(result)
  end

  def start(tests, queue, entries)
    results, out = IO.pipe(binmode: true)
    pid = fork do
      entries.close
      results.close
      # sysread, since read would fill a buffer with entries of the others.
      loop do
        index = queue.sysread(ENTRY).unpack1("N")
        suite, name = tests.fetch(index)
        out.write(Marshal.dump([index, suite.new(name).run]))
      rescue EOFError
        break
      end
      out.close
      $stdout.flush
      # Not exit: the parent's own handlers, Minitest's among them, are not
      # this process's to run.
      exit!(0)
    end
    out.close
    [pid, results]
  end
end
