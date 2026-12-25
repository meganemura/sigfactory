# Ways a nested group answers a name of the outer one for a hook of the outer one.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gk7(given) = [given]
      def self.gk8(given) = [given]
      def self.gk9(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "outer subject" do
        subject { "a" }
        before { Coupon.gk7(subject) }

        context "nested" do
          subject { 1 }
          it { true }
        end
      end

      RSpec.describe "a let in a loop" do
        let(:zname) { "a" }
        before { Coupon.gk8(zname) }

        context "nested" do
          [:zname].each { |made| let(made) { 1 } }
          it { true }
        end
      end

      RSpec.describe "a let without a block's value" do
        let(:zname) { "a" }
        before { Coupon.gk9(zname) }

        context "nested" do
          let(:zname, &-> { 1 })
          it { true }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gk7", nil, "[1]", "Coupon.gk7"],
  ["gk8", nil, "[1]", "Coupon.gk8"],
  ["gk9", nil, "[1]", "Coupon.gk9"]
].freeze
