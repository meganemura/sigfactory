# A block that a method of the group, or an example, runs on another object.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gh1(given) = [given]
      def self.gh2(given) = [given]
      def self.gh3(given) = [given]
      def self.gh4(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "turned" do
        let(:zname) { "a" }
        def turned(&run) = Struct.new(:zname).new(1).instance_exec(&run)

        it { turned { Coupon.gh1(zname) } }
        it do
          run = -> { Coupon.gh2(zname) }
          Struct.new(:zname).new(1).instance_exec(&run)
        end
        it do
          run = proc { Coupon.gh3(zname) }
          turned(&run)
        end
        it { turned { [1].each { Coupon.gh4(zname) } } }
      end
    RUBY
  }
}.freeze
CASES = [
  ["gh1", nil, "[1]", "Coupon.gh1"],
  ["gh2", nil, "[1]", "Coupon.gh2"],
  ["gh3", nil, "[1]", "Coupon.gh3"],
  ["gh4", nil, "[1]", "Coupon.gh4"]
].freeze
