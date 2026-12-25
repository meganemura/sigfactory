# A nested group or an example whose method comes from a module, a definer, a
# stub, or a let that a loop makes.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.take_gb2(given) = given || nil
      def self.take_gb8(given) = given || nil
      def self.take_gb9(given) = given || nil
      def self.take_gc2(given) = given || nil
      def self.take_gc3(given) = given || nil
      def self.take_gc4(given) = given || nil
      def self.take_gc6(given) = given || nil
      def self.take_gd7(given) = given || nil
      def self.take_gd8(given) = given || nil

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      module Zgb2
        def zgb2 = 1
      end

      RSpec.describe "outer gb2" do
        let(:zgb2) { "a" }
        before { Coupon.take_gb2(zgb2) }

        context "nested" do
          prepend Zgb2
          it { true }
        end
      end

      RSpec.describe "outer gb8" do
        let(:zgb8) { "a" }
        before { Coupon.take_gb8(zgb8) }

        context "nested" do
          %i[zgb8].each { |made| define_method(made) { 1 } }
          it { true }
        end
      end

      RSpec.describe "outer gb9" do
        let(:zgb9) { "a" }
        before { Coupon.take_gb9(zgb9) }

        context "nested" do
          [:zgb9].each { |made| let(made) { 1 } }
          it { true }
        end
      end

      module Letsgc2
        def self.included(base) = base.let(:zgc2) { 1 }
      end

      RSpec.describe "outer gc2" do
        let(:zgc2) { "a" }
        before { Coupon.take_gc2(zgc2) }

        context "nested" do
          include Letsgc2
          it { true }
        end
      end

      RSpec.describe "outer gc3" do
        let(:zgc3) { "a" }
        before { Coupon.take_gc3(zgc3) }

        context "nested" do
          define_method(:zgc3) { 1 }
          it { true }
        end
      end

      RSpec.describe "one example" do
        let(:zgc4) { "a" }
        it do
          define_singleton_method(:zgc4) { 1 }
          Coupon.take_gc4(zgc4)
        end
      end

      RSpec.describe "a def on self" do
        let(:zgc6) { "a" }
        it do
          def self.zgc6 = 1
          Coupon.take_gc6(zgc6)
        end
      end

      RSpec.describe "a stub" do
        let(:zgd7) { "a" }
        before { allow(self).to receive(:zgd7).and_return(1) }
        it { Coupon.take_gd7(zgd7) }
      end

      RSpec.describe "outer gd8" do
        let(:zgd8) { "a" }
        before { Coupon.take_gd8(zgd8) }

        context "nested" do
          let(:zgd8) { super().size }
          it { true }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gb2", nil, "1", "Coupon.take_gb2"],
  ["gb8", nil, "1", "Coupon.take_gb8"],
  ["gb9", nil, "1", "Coupon.take_gb9"],
  ["gc2", nil, "1", "Coupon.take_gc2"],
  ["gc3", nil, "1", "Coupon.take_gc3"],
  ["gc4", nil, "1", "Coupon.take_gc4"],
  ["gc6", nil, "1", "Coupon.take_gc6"],
  ["gd7", nil, "1", "Coupon.take_gd7"],
  ["gd8", nil, "1", "Coupon.take_gd8"]
].freeze
