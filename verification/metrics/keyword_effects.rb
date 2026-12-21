# frozen_string_literal: true

require_relative "../lean/selector_replay"

module KeywordEffects
  module_function

  # Each opaque step has a retaining and a deleting concrete witness.
  EVENTS = {
    put: ".write 1 1 true", remove: ".write 1 1 false",
    other_key: ".write 1 2 false", nested: ".write 2 1 true",
    opaque: ".havoc"
  }.freeze

  def agrees?(steps, choices)
    outer = { key: nil, items: [0] }
    same = outer
    array = outer[:items]
    steps.each do |step|
      case step
      when :put then same[:key] = nil
      when :remove then same.delete(:key)
      when :other_key then outer.delete(:items)
      when :nested then array[0] = 1
      when :opaque then same.delete(:key) if choices.shift
      end
    end
    outer[:key] == outer.fetch(:key)
  rescue KeyError
    false
  end

  def check
    lines = ["import KeywordEffects", "open Sigfactory.KeywordEffects"]
    counts = Hash.new(0)
    (0..3).each do |length|
      EVENTS.keys.repeated_permutation(length) do |steps|
        outcomes = [false, true].repeated_permutation(steps.count(:opaque)).map { |bits| agrees?(steps, bits) }
        expected = outcomes.all?
        counts[expected] += 1
        history = steps.reverse.map { |event| EVENTS.fetch(event) }.join(", ")
        lines << "#guard must 1 1 true [#{history}] == #{expected}"
      end
    end
    SelectorReplay.verify(lines)
    p counts
  end
end

KeywordEffects.check if $PROGRAM_NAME == __FILE__
