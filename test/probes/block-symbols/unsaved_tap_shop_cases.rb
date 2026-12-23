# frozen_string_literal: true

# `tap` on a record that may not be saved gives the record back, whatever the
# method passed to it gives. Another body of that method, which a module mixed
# in while the app runs has, still takes the type of a plain call away. In the
# form of bin/probe.
FILES = {
  "app/models/parcel_kind.rb" => "class ParcelKind\n  def self.mix(kind) = kind.include(ParcelLoud)\n  def self.loud = Class.new(Customer).tap { mix(_1) }.new.hush\nend\n",
  "app/models/parcel_loud.rb" => "module ParcelLoud\n  def hush = :odd\nend\n",
  "app/models/concerns/hushed.rb" => "module Hushed\n\n  def hush = 1\nend\n",
  "app/models/customer_box.rb" => "Customer.include(Hushed)\nclass CustomerBox\n  def go = Customer.new.tap(&:hush)\n  def said = Customer.new.hush\nend\n"
}.freeze
SHOP = { "write" => FILES }.freeze
CASES = [
  ["the record comes back (right)", nil, "CustomerBox.new.go", "CustomerBox#go"],
  ["a plain call", nil, "[CustomerBox.new.said, ParcelKind.loud].last", "CustomerBox#said"]
].freeze
