# frozen_string_literal: true

require_relative "../lean/selector_replay"

# Closed synthetic fixtures, with the reference implementations captured first.
methods = %i[merge [] default].to_h { |name| [name, Hash.instance_method(name)] }
override = {}
def override.default(_key) = 2
custom = {}
def custom.[](_key) = 2
fixtures = [{}, {}.dup, Hash.new(2), Hash.new { 2 }, override, custom]
lines = ["import RecordEdge", "open Sigfactory.RecordEdge",
         "def ok (xs : List Evidence) (i : Nat) := matchesAll [1,1,1,1] (xs[i]?.getD [])"]
rows = fixtures.map do |h|
  bits = methods.map { |name, impl| h.method(name) == impl.bind(h) }
  bits << (Hash.instance_method(:default).bind_call(h).nil? && h.default_proc.nil?)
  raise unless bits.all? == h.merge(x: h[:x]).fetch(:x).nil?

  "[#{bits.map { |b| b ? 'some 1' : 'some 0' }.join(',')}]"
end
rows << "[some 1,some 1,none,some 1]"
rows << "[]"
lines << "def facts : List Evidence := [#{rows.join(',')}]"
rows.each_index do |i|
  rows.each_index do |j|
    lines << "#guard check (ok facts) [(0,#{i}),(0,#{j})] == #{i < 2 && j < 2}"
  end
end
SelectorReplay.verify(lines)
puts "6 Ruby receivers, 2 incomplete rows and 64 edge pairs passed"
