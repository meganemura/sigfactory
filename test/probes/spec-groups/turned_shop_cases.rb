# A block of an example that code of the project runs on another object.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.take_ga1(given) = given || nil
      def self.take_ga2(given) = given || nil
      def self.take_ga3(given) = given || nil

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "turned" do
        let(:zga1) { "a" }
        def turned(&run) = Struct.new(:zga1).new(1).instance_exec(&run)
        it { turned { Coupon.take_ga1(zga1) } }
      end

      RSpec.describe "a lambda" do
        let(:zga2) { "a" }
        it do
          run = -> { Coupon.take_ga2(zga2) }
          Struct.new(:zga2).new(1).instance_exec(&run)
        end
      end

      RSpec.describe "turned" do
        let(:zga3) { "a" }
        def turned(&run) = Struct.new(:zga3).new(1).instance_exec(&run)
        it { turned { [1].each { Coupon.take_ga3(zga3) } } }
      end
    RUBY
  }
}.freeze
CASES = [
  ["ga1", nil, "1", "Coupon.take_ga1"],
  ["ga2", nil, "1", "Coupon.take_ga2"],
  ["ga3", nil, "1", "Coupon.take_ga3"]
].freeze
