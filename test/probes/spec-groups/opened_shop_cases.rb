# A block in an example that Ruby runs on another object by its text.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.zgd4 = 1
      def zgd5 = 1
      def self.take_ga0(given) = given || nil
      def self.take_gd0(given) = given || nil
      def self.take_gd1(given) = given || nil
      def self.take_gd3(given) = given || nil
      def self.take_gd4(given) = given || nil
      def self.take_gd5(given) = given || nil

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "a literal block" do
        let(:zga0) { "a" }
        it { Struct.new(:zga0).new(1).instance_exec { Coupon.take_ga0(zga0) } }
      end

      RSpec.describe "a class made in a let" do
        let(:zgd0) { "a" }
        let(:made) { Class.new { def self.zgd0 = 1; Coupon.take_gd0(zgd0) } }
        it { made }
      end

      RSpec.describe "a class below a model" do
        let(:zgd1) { "a" }
        it { Class.new(Coupon) { def self.zgd1 = 1; Coupon.take_gd1(zgd1) } }
      end

      RSpec.describe "a module" do
        let(:zgd3) { "a" }
        it do
          Module.new do
            def self.zgd3 = 1
            Coupon.take_gd3(zgd3)
          end
        end
      end

      RSpec.describe "a class opened" do
        let(:zgd4) { "a" }
        it { Coupon.class_eval { Coupon.take_gd4(zgd4) } }
      end

      RSpec.describe "a record opened" do
        let(:zgd5) { "a" }
        it { Coupon.new.instance_eval { Coupon.take_gd5(zgd5) } }
      end
    RUBY
  }
}.freeze
CASES = [
  ["ga0", nil, "1", "Coupon.take_ga0"],
  ["gd0", nil, "1", "Coupon.take_gd0"],
  ["gd1", nil, "1", "Coupon.take_gd1"],
  ["gd3", nil, "1", "Coupon.take_gd3"],
  ["gd4", nil, "1", "Coupon.take_gd4"],
  ["gd5", nil, "1", "Coupon.take_gd5"]
].freeze
