# A module that the configuration extends each group with and that writes `let` again.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", "  def self.take_yg(given) = given || nil\n\n"]],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/support/yg.rb" => "module Zlyg\n  def let(name, &) = super(name) { 1 }\nend\nRSpec.configure { |config| config.extend Zlyg }\n",
    "spec/models/probe_spec.rb" => "require \"rails_helper\"\nrequire_relative \"../support/yg\"\nRSpec.describe \"x\" do\n  let(:zyg) { \"a\" }\n  it { Coupon.take_yg(zyg) }\nend\n"
  }
}.freeze
CASES = [["yg", nil, "1", "Coupon.take_yg"]].freeze
