# A `context` of the project's own, whose block runs on a class that is no group.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.take_ge0(given) = given || nil
      def self.take_ge1(given) = given || nil

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\nmodule Turned\n  def context(*, &run) = Class.new(Struct.new(:id) { def self.zge0 = 1; def zge1 = 1 }, &run)\nend\nRSpec.configure { |config| config.extend Turned }\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "a context of the project's own" do
        def self.zge0 = "a"
        context "own" do
          kept = Coupon.take_ge0(zge0)
          it { kept.to_s }
        end
      end

      RSpec.describe "a context of the project's own" do
        let(:zge1) { "a" }
        context "own" do
          define_method(:run) { Coupon.take_ge1(zge1) }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["ge0", nil, "1", "Coupon.take_ge0"],
  ["ge1", nil, "1", "Coupon.take_ge1"]
].freeze
