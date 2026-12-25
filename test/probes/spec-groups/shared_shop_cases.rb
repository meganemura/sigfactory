# A let of a shared context, of a block handed to shared examples, of a group
# with no class, and of a group in a loop.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.take_gb3(given) = given || nil
      def self.take_gb4(given) = given || nil
      def self.take_ga4(given) = given || nil
      def self.take_ga5(given) = given || nil

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.shared_context "one gb3" do
        let(:zgb3) { 1 }
      end

      RSpec.describe "outer gb3" do
        let(:zgb3) { "a" }
        before { Coupon.take_gb3(zgb3) }

        context "nested" do
          include_context "one gb3"
          it { true }
        end
      end

      RSpec.shared_examples "handed gb4" do
        it { Coupon.take_gb4(zgb4) }
      end

      RSpec.describe "shared" do
        let(:zgb4) { "a" }
        it_behaves_like "handed gb4" do
          let(:zgb4) { 1 }
        end
      end

      RSpec.describe("braces") { let(:zga4) { 1 }; it { Coupon.take_ga4(zga4) } }

      RSpec.describe "a loop" do
        let(:zga5) { "a" }
        [1].each do |given|
          context "each" do
            let(:zga5) { given }
            it { Coupon.take_ga5(zga5) }
          end
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gb3", nil, "1", "Coupon.take_gb3"],
  ["gb4", nil, "1", "Coupon.take_gb4"],
  ["ga4", nil, "1", "Coupon.take_ga4"],
  ["ga5", nil, "1", "Coupon.take_ga5"]
].freeze
