# frozen_string_literal: true

SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/first_context.rb" => "class FirstContext < ActiveSupport::CurrentAttributes\n  def marker = 42\nend\n",
    "app/models/second_context.rb" => "class SecondContext < ActiveSupport::CurrentAttributes\n  def self.name = FirstContext.name\n  def marker = 'text'\nend\n"
  }
}.freeze

CASES = %w[FirstContext SecondContext].permutation.flat_map do |left, right|
  [
    ["#{left} first", nil, "ActiveSupport::CurrentAttributes.clear_all; #{left}.marker; #{right}.marker", "#{right}.marker"],
    ["#{right} instance", nil, "#{right}.new.marker", "#{right}#marker"]
  ]
end.freeze
