# frozen_string_literal: true

# A class of the app has an `==` that gives a number. Any value of a new record
# may be such an object: a default, one that a proc gives, a value of the
# mapping, or what a reader of the app's gives for the database. So no
# predicate that stands in front of a concern's method has a type.
odd = {
  "ObjectPass" => 'enum :status, { pending: "pending", paid: "paid" }, default: Flag.new',
  "ProcPass" => 'enum :status, { pending: "pending", paid: "paid" }, default: -> { Flag.new }',
  "GivenPass" => 'enum :status, { pending: "pending", paid: "paid" }, validate: true',
  "MappedPass" => 'enum :status, { pending: FlagText.new("pending"), paid: "paid" }, default: "pending"',
  "ReaderPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }, default: \"pending\"\n\n  private\n\n  def attribute_for_database(name) = Flag.new\n\n  public\n"
}
SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/flag.rb" => "class Flag\n  def ==(other) = 43\nend\n",
    "app/models/flag_text.rb" => "class FlagText < String\n  def ==(other) = 43\nend\n",
    "app/models/payable.rb" => "module Payable\n  def paid? = 9\nend\n",
    **odd.to_h do |name, body|
      ["app/models/#{name.sub("Pass", "_pass").downcase}.rb", <<~RUBY]
        class #{name} < ApplicationRecord
          self.table_name = "orders"
          include Payable
          #{body}
          def sample = #{name}.new.paid?
          def given = #{name}.new.tap { it.status = Flag.new }.paid?
          def safe = #{name}.new&.paid?
          def listed = [#{name}.new].first.paid?
          def other = #{name}.new.pending?
        end
      RUBY
    end
  }
}.freeze

CASES = [
  ["an object as the default", nil, "43", "ObjectPass#sample"],
  ["the same with safe navigation", nil, "43", "ObjectPass#safe"],
  ["the same from a list", nil, "43", "ObjectPass#listed"],
  ["an object that a proc gives", nil, "43", "ProcPass#sample"],
  ["an object that a writer takes", nil, "43", "GivenPass#given"],
  ["a value of the mapping", nil, "43", "MappedPass#sample"],
  ["a database reader of the app's", nil, "43", "ReaderPass#sample"],
  ["the concern's own method", nil, "9", "Payable#paid?"]
].freeze
