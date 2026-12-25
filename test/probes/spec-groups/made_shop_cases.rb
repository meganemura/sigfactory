# A nested group whose method a computed name makes.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gi8(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "a method made in a loop" do
        let(:zname) { "a" }
        before { Coupon.gi8(zname) }

        context "nested" do
          %i[zname].each { |made| define_method(made) { 1 } }
          it { true }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gi8", nil, "[1]", "Coupon.gi8"]
].freeze
