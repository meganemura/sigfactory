# frozen_string_literal: true

# The object that a callback of a model hands to a method of the app
# (SelfArguments). Each reader keeps what it is given. CS2 is the
# control, which gives the parameter the model's class. A lambda and a condition
# (CS1, CS3) run on the object too, and give no type yet. In the others the
# lambda runs on something else. An expression runs without the app, so it
# writes the class it needs.
reader = ->(name) { "class #{name}Reader\n  def self.keepit(item) = item\nend\n" }
FORMS = {
  "Lambda" => "after_save -> { LambdaReader.keepit(self) }",
  "Block" => "before_validation { BlockReader.keepit(self) }",
  "Condition" => "after_create :touch, if: -> { ConditionReader.keepit(self) }",
  "Scoped" => "scope :kept_ones, -> { ScopedReader.keepit(self) }",
  "Own" => "def self.after_keeping(run) = run.call\n  after_keeping -> { OwnReader.keepit(self) }",
  "Moved" => "after_save -> { 1.instance_exec { MovedReader.keepit(self) } }",
  "Elsewhere" => "Customer.after_save -> { ElsewhereReader.keepit(self) }"
}.freeze
SHOP = {
  "write" => FORMS.to_h { |name, line| ["app/models/#{name.downcase}_reader.rb", reader.(name)] }.merge(
    FORMS.to_h { |name, line| ["app/models/#{name.downcase}_order.rb", "class #{name}Order < ApplicationRecord\n  self.table_name = \"orders\"\n  #{line}\nend\n"] }
  )
}.freeze
CASES = [
  ["CS1 a lambda of after_save", nil, "class LambdaOrder; end; LambdaOrder.new", "LambdaReader.self.keepit(item)"],
  ["CS2 a block of before_validation", nil, "class BlockOrder; end; BlockOrder.new", "BlockReader.self.keepit(item)"],
  ["CS3 the condition of a callback", nil, "class ConditionOrder; end; ConditionOrder.new", "ConditionReader.self.keepit(item)"],
  ["CS4 a scope runs on a relation", nil, "ScopedOrder.all", "ScopedReader.self.keepit(item)"],
  ["CS5 a macro of the class", nil, "OwnOrder", "OwnReader.self.keepit(item)"],
  ["CS6 a block that runs on another object", nil, "1", "MovedReader.self.keepit(item)"],
  ["CS7 a callback of another class", nil, "Customer.new", "ElsewhereReader.self.keepit(item)"]
].freeze
