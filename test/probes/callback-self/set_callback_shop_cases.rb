# frozen_string_literal: true

# A set_callback of the app's own hands the block of a callback to something
# else than the object it is about (SelfArguments.callbacks_stand?).
SHOP = {
  "write" => {
    "app/models/held_reader.rb" => "class HeldReader\n  def self.keepit(item) = item\nend\n",
    "app/models/held_order.rb" => "class HeldOrder < ApplicationRecord\n  self.table_name = \"orders\"\n  def self.set_callback(name, *list, &run) = [*list, run].each { |one| one.call if one.respond_to?(:call) }\n  before_save { HeldReader.keepit(self) }\nend\n"
  }
}.freeze
CASES = [["CS8 a set_callback of the app's own", nil, "class HeldOrder; end; HeldOrder", "HeldReader.self.keepit(item)"]].freeze
