# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("array_index", application: false, plan: :required) do |check|
  require "active_support/core_ext/enumerable"
  check.holds("Array uses Enumerable and the core iterator") do
    Array.instance_method(:index_by).owner == Enumerable && Array.instance_method(:each).owner == Array &&
      Array.instance_method(:block_given?).owner == Kernel
  end
  results = check.observing do
    empty = [].index_by { raise "unexpected yield" }
    table = %w[first next last].index_by(&:length)
    check.holds("empty input gives an empty Hash and repeated keys keep the last value") do
      empty == {} && table == { 5 => "first", 4 => "last" }
    end
    [empty.empty? ? "empty" : "other", table[4], table[5], [1].index_by.class.name]
  end
  check.saw(results:)
end
