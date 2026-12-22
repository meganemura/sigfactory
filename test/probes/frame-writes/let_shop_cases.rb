# A memoized helper of RSpec hands a block to a method of the app that writes
# a local of the let through the binding of the block.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/models/fill.rb" => "module Fill\n  def self.fill(&blk) = blk.binding.local_variable_set(:x, \"s\")\nend\n",
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe Order do\n  let(:a) do\n    x = 1\n    Fill.fill { }\n    x\n  end\n  let(:b) { 1 }\nend\n"
  }
}.freeze
CASES = [
  ["a local of a let", nil, "\"s\"", "Sigfactory::Specs::Group*L3#a"],
  ["control, a let with no local", nil, "1", "Sigfactory::Specs::Group*L3#b"]
].freeze
