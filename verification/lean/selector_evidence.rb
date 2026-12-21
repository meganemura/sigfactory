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

  def key(pair)
    dep, id = tuple(pair, 2)
    raise ArgumentError unless DEPS.include?(dep)
    "(.#{dep}, #{nat(id)})"
  end

  def term(manifest, rows, contexts: false)
    expected, push, pins, keys = tuple(manifest, contexts ? 4 : 3)
    raise ArgumentError unless [true, false].include?(push)
    raise ArgumentError unless rows.is_a?(Array) && rows.size <= (contexts ? 64 : 4)
    cases = DEPS.zip(tuple(pins, 4)).map { |d, n| "| .#{d} => #{nat(n)}" }
    records = rows.map do |row|
      ids, dep, slots = tuple(row, 3)
      raise ArgumentError unless (contexts || DEPS.include?(dep)) && slots.is_a?(Array) && slots.length <= 256
      dependency = contexts ? key(dep) : ".#{dep}"
      "⟨#{stamp(ids)}, #{dependency}, [#{slots.map { slot(_1) }.join(",")}]⟩"
    end
    args = "#{stamp(expected)} #{push} (fun d => match d with #{cases.join(" ")})"
    data = "[#{records.join(",")}]"
    return "acceptRows #{args} #{data}" unless contexts

    raise ArgumentError unless keys.is_a?(Array) && keys.size <= 64
    "acceptContexts #{args} [#{keys.map { key(_1) }.join(",")}] #{data}"
  end
end

if $PROGRAM_NAME == __FILE__
  contexts = ARGV.first == "--contexts"
  ARGV.shift if contexts
  abort "usage: selector_evidence.rb [--contexts] MANIFEST.json ROWS.json" unless ARGV.length == 2
  term = SelectorEvidence.term(*ARGV.map { |path| JSON.parse(File.read(path)) }, contexts: contexts)
  SelectorReplay.verify(["import EachSelector", "open Sigfactory.EachSelector", "#guard #{term}"])
  puts "Required lookup snapshots match the manifest"
end
