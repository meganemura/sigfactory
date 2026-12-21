# frozen_string_literal: true

require "digest"
require "json"
require "tempfile"
require "open3"
require_relative "range_observation"

# One fresh MRI process per observation. Keep raw instruction sequences
# local. Replaying the evidence still requires a trusted original capture.
class RangeSnapshot
  def initialize(source, signature)
    @source = File.realpath(source)
    @signature = File.realpath(signature)
    @inputs = inputs
    @scripts = []
  end

  def load_target(&block)
    monitor = TracePoint.new(:script_compiled) do |event|
      script = event.instruction_sequence
      @scripts << script if script.absolute_path == @source && event.eval_script.nil?
    end
    monitor.enable(target_thread: Thread.current, &block)
  end

  def verify_inputs!(saved)
    raise "stale inputs" unless inputs == @inputs && @inputs == saved
  end

  def capture(receiver, name, hours)
    verify_inputs!(@inputs)
    method = receiver.public_method(name)
    code = RubyVM::InstructionSequence.of(method)
    raise "unbound source" unless @scripts.one? && code && contains?(@scripts.first, code)

    evidence = nil
    RangeObservation.check(receiver, name, @signature, hours) { |row| evidence = row }
    raise "changed definition" unless receiver.public_method(name) == method
    verify_inputs!(@inputs)
    { inputs: @inputs, owner: method.owner.name, method: name.to_s, evidence: evidence }
  end

  # Executes the explicitly supplied trusted method again. Compare only
  # the normalized observation, never process-local object addresses.
  def reobserve(record, receiver, name, count)
    owner = receiver.public_method(name).owner.name
    replay(record, owner, name, count)
    fresh = JSON.parse(JSON.generate(capture(receiver, name, (0...count).to_a)))
    raise "observation changed" unless fresh == record

    true
  end

  # Historical evidence only. No runtime dispatch or reload check.
  def replay(record, owner, name, count)
    raise "wrong target" unless record.fetch("owner") == owner && record.fetch("method") == name.to_s
    saved = record.fetch("inputs")
    verify_inputs!(saved)
    Tempfile.create do |file|
      file.write(JSON.generate(record.fetch("evidence")))
      file.flush
      out, status = Open3.capture2e("bin/lean-run", "verification/lean/RangeCertificate.lean",
                                   file.path, Integer(count).to_s, chdir: File.expand_path("../..", __dir__))
      raise "certificate rejected" unless status.success? && out.lines.last&.strip == "observed range accepted"
    end
    verify_inputs!(saved)
    true
  end

  private

  def inputs
    [@source, @signature].map { |path| Digest::SHA256.file(path).hexdigest }
  end

  def contains?(script, code)
    return true if script.equal?(code)

    script.each_child { |child| return true if contains?(child, code) }
    false
  end
end
