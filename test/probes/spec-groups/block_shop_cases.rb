# Blocks in an example group that Ruby, Rails, or RSpec runs on another object.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.zname = 1
      def zname = 1
      def self.gk0(given) = [given]
      def self.gk1(given) = [given]
      def self.gk2(given) = [given]
      def self.gk3(given) = [given]
      def self.gk4(given) = [given]
      def self.gk5(given) = [given]
      def self.gk6(given) = [given]
      def self.gg4(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "a class made in a let" do
        let(:zname) { "a" }
        let(:made) { Class.new { def self.zname = 1; Coupon.gk0(zname) } }
        it { made }
      end

      RSpec.describe "a class made below a model" do
        let(:zname) { "a" }
        it { Class.new(Coupon) { def self.zname = 1; Coupon.gk1(zname) } }
      end

      RSpec.describe "a struct" do
        let(:zname) { "a" }
        it { Struct.new(:zname) { def call = Coupon.gk2(zname) }.new(1).call }
      end

      RSpec.describe "a module" do
        let(:zname) { "a" }
        it do
          Module.new do
            def self.zname = 1
            Coupon.gk3(zname)
          end
        end
      end

      RSpec.describe "a class opened" do
        let(:zname) { "a" }
        it { Coupon.class_eval { Coupon.gk4(zname) } }
      end

      RSpec.describe "a record opened" do
        let(:zname) { "a" }
        it { Coupon.new.instance_eval { Coupon.gk5(zname) } }
      end

      RSpec.describe "a singleton class" do
        let(:zname) { "a" }
        it do
          one = Object.new
          class << one
            def zname = 1
            def call = Coupon.gk6(zname)
          end
          one.call
        end
      end

      RSpec.describe "right" do
        let(:zname) { "a" }
        it { [1].each { |_| Coupon.gg4(zname) } }
      end
    RUBY
  }
}.freeze
CASES = [
  ["gk0", nil, "[1]", "Coupon.gk0"],
  ["gk1", nil, "[1]", "Coupon.gk1"],
  ["gk2", nil, "[1]", "Coupon.gk2"],
  ["gk3", nil, "[1]", "Coupon.gk3"],
  ["gk4", nil, "[1]", "Coupon.gk4"],
  ["gk5", nil, "[1]", "Coupon.gk5"],
  ["gk6", nil, "[1]", "Coupon.gk6"],
  ["right, gg4", nil, "[\"a\"]", "Coupon.gg4"]
].freeze
