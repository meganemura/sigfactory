# frozen_string_literal: true

# The object that a callback of a model hands to a method of the app
# (SelfArguments). Each reader keeps what it is given. CS1 to CS3 are the
# controls, which give the parameter the model's class. In the others the
# lambda runs on something else. An expression runs without the app, so it
# writes the class it needs.
reader = ->(name) { "class #{name}Reader\n  def self.note(item) = item\nend\n" }
FORMS = {
  "Lambda" => "after_save -> { LambdaReader.note(self) }",
  "Block" => "before_validation { BlockReader.note(self) }",
  "Condition" => "after_create :touch, if: -> { ConditionReader.note(self) }",
  "Scoped" => "scope :noted, -> { ScopedReader.note(self) }",
  "Own" => "def self.after_noting(run) = run.call\n  after_noting -> { OwnReader.note(self) }",
  "Moved" => "after_save -> { 1.instance_exec { MovedReader.note(self) } }",
  "Elsewhere" => "Customer.after_save -> { ElsewhereReader.note(self) }"
}.freeze
SHOP = {
  "write" => FORMS.to_h { |name, line| ["app/models/#{name.downcase}_reader.rb", reader.(name)] }.merge(
    FORMS.to_h { |name, line| ["app/models/#{name.downcase}_order.rb", "class #{name}Order < ApplicationRecord\n  self.table_name = \"orders\"\n  #{line}\nend\n"] }
  )
}.freeze
CASES = [
  ["CS1 a lambda of after_save", nil, "class LambdaOrder; end; LambdaOrder.new", "LambdaReader.self.note(item)"],
  ["CS2 a block of before_validation", nil, "class BlockOrder; end; BlockOrder.new", "BlockReader.self.note(item)"],
  ["CS3 the condition of a callback", nil, "class ConditionOrder; end; ConditionOrder.new", "ConditionReader.self.note(item)"],
  ["CS4 a scope runs on a relation", nil, "ScopedOrder.all", "ScopedReader.self.note(item)"],
  ["CS5 a macro of the class", nil, "OwnOrder", "OwnReader.self.note(item)"],
  ["CS6 a block that runs on another object", nil, "1", "MovedReader.self.note(item)"],
  ["CS7 a callback of another class", nil, "Customer.new", "ElsewhereReader.self.note(item)"]
].freeze
