# frozen_string_literal: true

require "json"
require_relative "selector_replay"

# Inputs are positional arrays. Do not interpolate raw evidence into Lean.
module SelectorEvidence
  extend self
  DEPS = %w[iterate symbolTest hashTest append].freeze

  def tuple(value, size)
    raise ArgumentError unless value.is_a?(Array) && value.length == size
    value
  end

  def nat(x)
    raise ArgumentError unless x.is_a?(Integer) && x.between?(0, 2**64 - 1)
    x
  end

  def stamp(ids)
    "⟨#{tuple(ids, 3).map { nat(_1) }.join(",")}⟩"
  end

  def slot(x)
    case x
    when nil then "none"
    when "miss", "blocked" then "some .#{x}"
    else "some (.body #{nat(x)})"
    end
  end

  def term(manifest, rows)
    expected, push, pins = tuple(manifest, 3)
    raise ArgumentError unless [true, false].include?(push)
    raise ArgumentError unless rows.is_a?(Array) && rows.size <= 4
    cases = DEPS.zip(tuple(pins, 4)).map { |d, n| "| .#{d} => #{nat(n)}" }
    records = rows.map do |row|
      ids, dep, slots = tuple(row, 3)
      raise ArgumentError unless DEPS.include?(dep) && slots.is_a?(Array) && slots.length <= 256
      "⟨#{stamp(ids)}, .#{dep}, [#{slots.map { slot(_1) }.join(",")}]⟩"
    end
    "acceptRows #{stamp(expected)} #{push} (fun d => match d with #{cases.join(" ")}) [#{records.join(",")}]"
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: selector_evidence.rb MANIFEST.json ROWS.json" unless ARGV.length == 2
  term = SelectorEvidence.term(*ARGV.map { |path| JSON.parse(File.read(path)) })
  SelectorReplay.verify(["import EachSelector", "open Sigfactory.EachSelector", "#guard #{term}"])
  puts "Required lookup snapshots match the manifest"
end
