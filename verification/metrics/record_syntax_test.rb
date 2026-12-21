# frozen_string_literal: true

require_relative "record_syntax"
require_relative "../lean/selector_replay"

def extract(source)
  result = Prism.parse("h = other = {}; #{source}")
  raise result.errors.inspect unless result.success?
  RecordSyntax.extract(result.value.statements.body.last, symbols: %i[red blue])
end

[
  "other[:x]", "h.fetch(:x) { |h| h[:x] }", "h.fetch(:x) { h.clear; h[:y] }",
  "h.fetch(:x, h[:y])", "h.fetch(:x) { other[:x] }", "h&.[](:x)", "h[other]",
  "h.fetch(:x) { h[:x] = nil }", "h.fetch(:x, &:to_s)", "h[:x, :y]"
].each { |expr| raise expr if extract("h.merge(x: #{expr})") }
["h.merge(x: nil) { nil }", "h.merge(x: nil, y: nil)", "h.merge(**other)",
 "h&.merge(x: nil)", "h.merge!(x: nil)"].each { |source| raise source if extract(source) }

lines = ["import RecordSyntax", "open Sigfactory.RecordSyntax Sigfactory.RecordSchema"]
cells = [{}, { x: nil }, { x: 3 }]
["nil", ":red", ":blue", "h[:x]", "h[:y]", "h.fetch(:x) { h[:y] }",
 "h.fetch(:y) { h.fetch(:x) { h[:y] } }"].each do |expr|
  source = "h.merge(x: #{expr})"
  keys, term = extract(source) || raise(source)
  # Only these fixed test literals are executed.
  run = eval("->(h) { #{source} }")
  cells.product(cells).each do |a, b|
    h = a.merge(b.transform_keys { :y })
    values = keys.map { |k| h.key?(k) ? "some #{h[k] || 0}" : "none" }
    env = "(fun i => [#{values.join(',')}][i]?.getD none)"
    value = run.call(h).fetch(:x)
    expected = { red: 1, blue: 2 }.fetch(value, value || 0)
    lines << "#guard run (fun _ => some 1) #{env} (lower (#{term})) == some (some #{expected})"
  end
end
SelectorReplay.verify(lines)
puts "63 Ruby outputs and 15 rejected shapes passed"
