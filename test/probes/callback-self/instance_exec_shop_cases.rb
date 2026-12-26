# frozen_string_literal: true

# An instance_exec of the app's own hands the block of a callback to something
# else than the object it is about (SelfArguments.callbacks_stand?).
SHOP = {
  "write" => {
    "app/models/held_reader.rb" => "class HeldReader\n  def self.keepit(item) = item\nend\n",
    "app/models/held_order.rb" => "class HeldOrder < ApplicationRecord\n  self.table_name = \"orders\"\n  def instance_exec(*all, &run) = Customer.new.instance_eval(&run)\n  before_save { HeldReader.keepit(self) }\nend\n"
  }
}.freeze
CASES = [["CS9 an instance_exec of the app's own", nil, "Customer.new", "HeldReader.self.keepit(item)"]].freeze
