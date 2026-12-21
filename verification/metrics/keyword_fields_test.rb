# frozen_string_literal: true

require "rbs"
require_relative "../lean/selector_replay"

class RecordReceiver
  attr_reader :packet

  def initialize(packet)
    @packet = packet
  end
end

lines = ["import KeywordFields", "open Sigfactory.KeywordFields"]
keys = { x: 1, y: 2 }
tags = { NilClass => 0, String => 1, Integer => 2 }
inputs = [{ x: nil }, { x: "s" }, { x: 3 }, { y: 4 }, { y: 1, x: "s" }]
count = 0
0.upto(2) do |size|
  inputs.repeated_permutation(size) do |calls|
    packets = calls.map { |kw| RecordReceiver.new(**kw).packet }
    raise unless packets == calls

    terms = calls.map do |kw|
      names = kw.keys.map { |key| keys.fetch(key) }
      x, y = keys.keys.map { |key| tags.fetch(kw[key].class) }
      "⟨#{names.inspect}, (fun k => if k == 1 then #{x} else #{y}), fun _ => []⟩"
    end
    keys.each do |key, id|
      expected = "none"
      if packets.any? && packets.all? { |packet| packet.key?(key) }
        values = packets.map { |packet| packet.fetch(key) }
        expected = "some #{values.map { |v| tags.fetch(v.class) }.inspect}"
        types = values.map { |v| v.nil? ? "nil" : v.class.name }.uniq
        method = RBS::Parser.parse_method_type("({ #{key}: #{types.join(' | ')} } packet) -> void")
        record = method.type.required_positionals.fetch(0).type
        raise unless record.fields.fetch(key).to_s == types.join(" | ") && record.optional_fields.empty?
      end
      lines << "#guard infer [#{terms.join(', ')}] #{id} id == #{expected}"
      count += 1
    end
  end
end
begin
  RecordReceiver.new(**{})
  raise "empty keyword packet bound"
rescue ArgumentError
  raise unless RecordReceiver.new({}).packet.empty?
end
SelectorReplay.verify(lines)
puts "#{count} field checks and empty-packet contrast passed"
