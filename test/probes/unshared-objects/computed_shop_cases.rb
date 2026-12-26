# frozen_string_literal: true

# A class found by a computed name may be any class of the app, so what is
# called on it may run on each (UnsharedObjects). See shop_cases.rb.
keeper = ->(name, code = "", more = "") { "class #{name}\n  def self.one = new.call(1)\n  def call(item) = @kept = item\n  #{code}\nend\n#{more}" }
FORMS = {
  "apart" => keeper.("Apart"),
  "computed" => keeper.("Computed", "", "class ComputedUser\n  def go(name) = name.constantize.call(:odd)\nend\n").sub("def self.one", "def self.call(item) = new.call(item)\n  def self.one")
}.freeze
SHOP = { "write" => FORMS.to_h { |name, text| ["app/models/#{name}.rb", text] } }.freeze
CASES = [
  ["KC1 the class that answers it", nil, ":odd", "Computed#call(item)"],
  ["KC2 a class that a name may give too", nil, ":odd", "Apart#call(item)"]
].freeze
