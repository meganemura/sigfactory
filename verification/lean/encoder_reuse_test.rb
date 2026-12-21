# frozen_string_literal: true

# Single-thread fixture. Observer sees just two known Ruby writers.
require "active_support/json"

class StatefulEncoderProbe
  class << self
    attr_accessor :initial, :during
  end

  attr_writer :answer

  def initialize(*)
    self.class.during&.call
    @answer = self.class.initial
  end

  def encode(*) = @answer
end

encoding = ActiveSupport::JSON::Encoding
original = encoding.json_encoder
probe = StatefulEncoderProbe
writers = [encoding.method(:json_encoder=).owner, probe]
epoch = depth = 0
ticket = -> { epoch if depth.zero? }
trace = TracePoint.new(:call, :return, :c_call, :c_return) do |event|
  next unless (event.defined_class == writers[0] && event.method_id == :json_encoder=) ||
              (event.defined_class == writers[1] && event.method_id == :answer=)
  if event.event == :call || event.event == :c_call
    epoch += 1
    depth += 1
  else
    depth -= 1
  end
end
cache = -> { encoding.instance_variable_get(:@encoder_without_options) }
begin
  trace.enable do
    probe.initial = "first"
    encoding.json_encoder = probe
    first = cache.call
    before = ticket.call
    raise unless before && {}.to_json == "first"
    probe.initial = []
    probe.during = -> { raise "issued during install" if ticket.call }
    encoding.json_encoder = probe
    second = cache.call
    raise if first.equal?(second) || before == ticket.call
    raise unless encoding.json_encoder == probe && {}.to_json == []
    before = ticket.call
    second.answer = "again"
    raise unless second.equal?(cache.call) && before != ticket.call && {}.to_json == "again"
    before = ticket.call
    probe.during = -> { raise ArgumentError, "failed install" }
    begin
      encoding.json_encoder = probe
      raise "expected failure"
    rescue ArgumentError => e
      raise unless e.message == "failed install"
    end
    raise unless ticket.call && before != ticket.call
    # Negative control. An unobserved mutation defeats clock equality.
    before = ticket.call
    second.instance_variable_set(:@answer, [])
    raise unless before == ticket.call && {}.to_json == []
  end
ensure
  encoding.json_encoder = original
end
puts "Same-class reinstall, mutation and failed install invalidated. Untracked write missed as expected."
