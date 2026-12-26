# frozen_string_literal: true

# Code that runs the filters on another object hands the block of a callback to something
# else than the object it is about (SelfArguments.callbacks_stand?).
SHOP = {
  "write" => {
    "app/models/held_reader.rb" => "class HeldReader\n  def self.keepit(item) = item\nend\n",
    "app/models/held_order.rb" => "class HeldOrder < ApplicationRecord\n  self.table_name = \"orders\"\n  def self.run_all = _save_callbacks.to_a.each { |one| Customer.new.instance_exec(&one.filter) if one.filter.is_a?(Proc) }\n  before_save { HeldReader.keepit(self) }\nend\n"
  }
}.freeze
CASES = [["CS11 code that runs the filters on another object", nil, "Customer.new", "HeldReader.self.keepit(item)"]].freeze
