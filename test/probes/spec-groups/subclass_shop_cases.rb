# A let by the name of a method that RSpec gives every example.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gl2(given) = [given]
      def self.gl3(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "defined on the group" do
        let(:zname) { "a" }
        before { Coupon.gl2(zname) }

        context "nested" do
          define_method(:zname) { 1 }
          it { true }
        end
      end

      RSpec.describe "defined on one example" do
        let(:zname) { "a" }
        it do
          define_singleton_method(:zname) { 1 }
          Coupon.gl3(zname)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gl2", nil, "[1]", "Coupon.gl2"],
  ["gl3", nil, "[1]", "Coupon.gl3"]
].freeze
