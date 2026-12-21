# frozen_string_literal: true

require_relative "range_snapshot"
require "tmpdir"

def reject(reason)
  yield
  raise "accepted stale record"
rescue RuntimeError => error
  raise unless error.message == reason
end

Dir.mktmpdir do |dir|
  source = File.join(dir, "probe.rb")
  sig = File.join(dir, "probe.rbs")
  File.write(source, "class RangeProbe; def hours; (0...2).map { |h| Time.utc(2000,1,1,h) }; end; end")
  File.write(sig, "class ::RangeProbe\n  def hours: () -> ::Array[::Time]\nend")
  snapshot = RangeSnapshot.new(source, sig)
  snapshot.load_target { load source }
  record = JSON.parse(JSON.generate(snapshot.capture(RangeProbe.new, :hours, [0, 1])))
  replay = -> { RangeSnapshot.new(source, sig).replay(record, "RangeProbe", :hours, 2) }
  raise unless replay.call
  reject("wrong target") { snapshot.replay(record, "Other", :hours, 2) }
  record["evidence"]["returned"].reverse!
  reject("certificate rejected", &replay)
  record["evidence"]["returned"].reverse!
  [source, sig].each do |path|
    original = File.binread(path)
    File.write(path, original + "\n")
    reject("stale inputs", &replay)
    File.binwrite(path, original)
  end
  live = -> { snapshot.reobserve(record, RangeProbe.new, :hours, 2) }
  raise unless live.call
  load source
  raise unless replay.call
  reject("unbound source", &live)
  replacement = RangeSnapshot.new(source, sig)
  replacement.load_target { load source }
  raise unless replacement.reobserve(record, RangeProbe.new, :hours, 2)
  # Keep the process-wide prepend isolated from the test runner.
  pid = fork do
    Range.prepend(Module.new do
      def map(&block)
        super(&block)
      end
    end)
    raise unless replay.call
    reject("dispatch changed") { replacement.reobserve(record, RangeProbe.new, :hours, 2) }
  end
  raise unless Process.wait2(pid).last.success?
end
