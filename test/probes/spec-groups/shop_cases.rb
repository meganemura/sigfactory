# What an example, a hook, or a let of RSpec passes to the app's own methods.
# The body of a group runs on the group's class and an example on an object of
# it, so a name there is the group's let. A nested group may answer the name
# with a value of its own, and some code in a group runs on another object.
# The values are what rspec-core 3.13 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.take_gg0(given) = given || nil
      def self.take_gg1(given) = given || nil
      def self.take_gg2(given) = given || nil
      def self.take_gb0(given) = given || nil
      def self.take_gb1(given) = given || nil
      def self.take_gb5(given) = given || nil
      def self.take_gb6(given) = given || nil
      def self.take_gb7(given) = given || nil
      def self.take_gc0(given) = given || nil
      def self.take_gc1(given) = given || nil
      def self.take_gc5(given) = given || nil
      def self.take_gc7(given) = given || nil
      def self.take_gd2(given) = given || nil
      def self.take_gd6(given) = given || nil
      def self.take_gd9(given) = given || nil

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "right" do
        let(:rname) { "a" }
        before { Coupon.take_gg0(rname) }
        it { Coupon.take_gg1(rname) }

        context "nested" do
          it { [1].each { |_| Coupon.take_gg2(rname) } }
        end
      end

      RSpec.describe "outer gb0" do
        let(:zgb0) { "a" }
        before { Coupon.take_gb0(zgb0) }

        context "nested" do
          let(:zgb0) { 1 }
          it { true }
        end
      end

      RSpec.describe "outer def" do
        def zgb1 = "a"
        before { Coupon.take_gb1(zgb1) }

        context "nested" do
          def zgb1 = 1
          it { true }
        end
      end

      RSpec.describe "kept" do
        let(:zgb5) { "a" }
        before { @kept = zgb5 }
        it { @kept.to_s }

        context "nested" do
          before { @kept = 1 }
          it { Coupon.take_gb5(@kept) }
        end
      end

      RSpec.describe "around" do
        let(:zgb6) { "a" }
        around do |example|
          kept = Coupon.take_gb6(zgb6)
          example.run if kept
        end

        context "nested" do
          let(:zgb6) { 1 }
          it { true }
        end
      end

      RSpec.describe "a local" do
        given = "a"
        given = 1 if given
        it { Coupon.take_gb7(given) }
      end

      RSpec.describe "outer gc0" do
        let(:zgc0) { "a" }
        before { Coupon.take_gc0(zgc0) }

        context "nested" do
          let(:zgc0, &-> { 1 })
          it { true }
        end
      end

      RSpec.describe "outer subject" do
        subject { "a" }
        before { Coupon.take_gc1(subject) }

        context "nested" do
          subject { 1 }
          it { true }
        end
      end

      RSpec.describe "a def in an example" do
        let(:zgc5) { "a" }
        it do
          def zgc5 = 1
          Coupon.take_gc5(zgc5)
        end
      end

      RSpec.describe "a matcher" do
        let(:zgc7) { "a" }
        RSpec::Matchers.define :zz do
          def zgc7 = 1
          match { |_| Coupon.take_gc7(zgc7) }
        end
        it { expect(1).to zz }
      end

      RSpec.describe "a struct" do
        let(:zgd2) { "a" }
        it { Struct.new(:zgd2) { def call = Coupon.take_gd2(zgd2) }.new(1).call }
      end

      RSpec.describe "a singleton class" do
        let(:zgd6) { "a" }
        it do
          one = Object.new
          class << one
            def zgd6 = 1
            def call = Coupon.take_gd6(zgd6)
          end
          one.call
        end
      end

      RSpec.describe "a page" do
        let(:zgd9) { "a" }
        it do
          Class.new(ActionController::Base) do
            def zgd9 = 1
            before_action { Coupon.take_gd9(zgd9) }
          end
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gg0 right", nil, "\"a\"", "Coupon.take_gg0"],
  ["gg1 right", nil, "\"a\"", "Coupon.take_gg1"],
  ["gg2 right", nil, "\"a\"", "Coupon.take_gg2"],
  ["gb0", nil, "1", "Coupon.take_gb0"],
  ["gb1", nil, "1", "Coupon.take_gb1"],
  ["gb5", nil, "1", "Coupon.take_gb5"],
  ["gb6", nil, "1", "Coupon.take_gb6"],
  ["gb7", nil, "1", "Coupon.take_gb7"],
  ["gc0", nil, "1", "Coupon.take_gc0"],
  ["gc1", nil, "1", "Coupon.take_gc1"],
  ["gc5", nil, "1", "Coupon.take_gc5"],
  ["gc7", nil, "1", "Coupon.take_gc7"],
  ["gd2", nil, "1", "Coupon.take_gd2"],
  ["gd6", nil, "1", "Coupon.take_gd6"],
  ["gd9", nil, "1", "Coupon.take_gd9"]
].freeze
