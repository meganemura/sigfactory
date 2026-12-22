# frozen_string_literal: true

# Declares an attribute of each type on a made-up form class, writes each
# of a list of values to it, reads it, and applies the changes as Dirty
# does. It hands the contract the classes each reader gave. It runs on the
# locked archive of Active Model and boots no application.

require_relative "../../../conformance"

Contracts::Conformance.run("form_attributes", on: :archives, dependencies_of: %w[activemodel]) do |check|
  require "active_support/all"
  require "active_model"
  require "bigdecimal/util"

  # Each converts as Ruby's own classes do, or raises.
  values = [nil, "", " ", "3", "three", "1.5", "true", "off", 0, 3, 2**70, 1.5, -0.0, BigDecimal("2.5"), 3r, true, false, :word, :off,
            [], [1], {}, { "a" => 1 }, Date.new(2026, 1, 2), Time.at(0), 1..2, Object.new, 3.days]
  types = { "integer" => [:integer], "big_integer" => [:big_integer], "float" => [:float], "decimal" => [:decimal],
            "decimal, scale: 0" => [:decimal, { scale: 0 }], "boolean" => [:boolean], "string" => [:string], "immutable_string" => [:immutable_string] }
  read = lambda do |form, classes|
    classes << form.slot.class.name
  rescue NoMethodError, TypeError, ArgumentError, FloatDomainError
    # The cast raises, so the reader gives nothing.
  end
  reads = check.observing do
    types.transform_values do |type, options|
      klass = Class.new do
        include ActiveModel::Model
        include ActiveModel::Attributes
        include ActiveModel::Dirty
        define_singleton_method(:name) { "ParcelForm" }
        attribute :slot, type, **(options || {})
        attribute :other, :string
      end
      classes = []
      kept = klass.new
      values.each do |value|
        fresh = klass.new(slot: value)
        read.(fresh, classes)
        read.(fresh.dup, classes)
        read.(klass.new(slot: value).freeze, classes)
        begin
          fresh.changes_applied
          read.(fresh, classes)
          kept.slot = value
          kept.changes_applied
          read.(kept, classes)
          kept.restore_attributes
        rescue NoMethodError, TypeError, ArgumentError, FloatDomainError, ActiveModel::RangeError
          kept = klass.new
        end
      end
      read.(Class.new(klass) { attribute :slot, default: -> { "7" } }.new, classes)
      classes.uniq.sort
    end
  end
  check.holds("a write of one attribute leaves the other as it was") do
    form = Class.new do
      include ActiveModel::Model
      include ActiveModel::Attributes
      attribute :slot, :integer
      attribute :other, :string
    end.new(other: "kept")
    form.slot = "3"
    form.other == "kept"
  end
  check.saw(reads:)
end
