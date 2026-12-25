# An example that gives itself a method.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gl4(given) = [given]
      def self.gl5(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "a def in an example" do
        let(:zname) { "a" }
        it do
          def zname = 1
          Coupon.gl4(zname)
        end
      end

      RSpec.describe "a def on self" do
        let(:zname) { "a" }
        it do
          def self.zname = 1
          Coupon.gl5(zname)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gl4", nil, "[1]", "Coupon.gl4"],
  ["gl5", nil, "[1]", "Coupon.gl5"]
].freeze
