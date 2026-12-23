# frozen_string_literal: true

# In a booted app, a class below overrides what Rails writes for the model above:
# a column, an association, a delegate line, and a query on the class.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/models/slip.rb" => "class Slip < ApplicationRecord\n  self.table_name = \"orders\"\n  belongs_to :customer, optional: true\n  delegate :email, to: :customer\n  def shown = note\n  def who = email\n  def kept = created_at\n  def owner = customer\n  def key = to_param\n  def sum = total_before_type_cast\n  def asked = note?\n  def rows = self.class.where(id: 1)\n  def self.all_rows = where(id: 1)\n  def self.one = find_by(id: 1)\nend\n",
  "app/models/slip_below.rb" => "class SlipBelow < Slip\n  def note = 5\n  def email = 7\n  def customer = :nobody\n  def to_param = 9\n  def note? = :perhaps\n  def self.where(*, **) = [1]\n  def self.find_by(*, **) = 3\nend\n"
} }.freeze
CASES = [
  ["a column", nil, "5", "Slip#shown"], ["a delegate line", nil, "7", "Slip#who"], ["control", nil, "Time.current", "Slip#kept"], ["an association", nil, ":nobody", "Slip#owner"],
  ["to_param", nil, "9", "Slip#key"], ["a question of a column", nil, ":perhaps", "Slip#asked"], ["a query on the class", nil, "[1]", "Slip#rows"], ["a query in a class method", nil, "[1]", "Slip.all_rows"], ["find_by in a class method", nil, "3", "Slip.one"]
].freeze
