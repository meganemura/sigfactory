# frozen_string_literal: true

# A local that `||=` writes on, where each write of it stores a record or nil,
# is one of those, whichever stands. A def that changes such a value changes
# no list. Where one write may store a list, the checkers leave it out after
# `||=`, and the def holds no type, or one with the list in it.
BODIES = {
  "two_records" => "one = Customer.find_by(name: \"Ada\")\none ||= Customer.new if sure\none.name = \"Eve\" if one\none",
  "a_copy_of_it" => "one = Customer.find_by(name: \"Ada\")\none ||= Customer.new if sure\ntwo = one\ntwo.name = \"Eve\" if two\ntwo",
  "a_list_before" => "one = @rows unless sure\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none",
  "a_copied_list" => "row = @rows unless sure\nrow ||= Customer.new\none = row\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none",
  "a_list_in_a_block" => "one = nil\n[1].each { one = @rows } unless sure\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none",
  "a_part_of_a_pair" => "one, two = sure ? [nil, 1] : [@rows, 1]\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none",
  "a_pattern" => "case { a: @rows }\nin { a: one } then nil\nend\none = nil if sure\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none",
  "an_and" => "one = Customer.new\none &&= @rows unless sure\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none",
  "a_list_kept" => "one = Customer.new if sure\none ||= sure ? nil : @rows\none ||= Customer.new\none.is_a?(Array) ? one << \"s\" : one.name = \"Eve\"\none"
}.freeze

SHOP = {
  "write" => {
    "app/models/shelf.rb" => <<~RUBY
      class Shelf
        def initialize = @rows = [1]
        def rows = @rows
        def handed(sure) = taken(sure ? nil : @rows)
      #{BODIES.map { |name, body| "  def #{name}(sure)\n#{body.gsub(/^/, "    ")}\n  end\n" }.join}
        private def taken(one)
          one ||= Customer.new
          one.is_a?(Array) ? one << "s" : one.name = "Eve"
          one
        end
      end
    RUBY
  }
}.freeze

RECORD = "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"
CASES = [
  ["two records", nil, RECORD, "Shelf#two_records"],
  ["a copy of the local", nil, RECORD, "Shelf#a_copy_of_it"],
  *(BODIES.keys.drop(2) + ["handed"]).map { |name| ["#{name.tr("_", " ")}: the list", nil, "[1, \"s\"]", "Shelf##{name}"] },
  ["the variable itself", nil, "[1, \"s\"]", "Shelf#rows"]
].freeze
