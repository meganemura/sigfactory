# A module that gives the group it is mixed into a let.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gl0(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      module Lets
        def self.included(base) = base.let(:zname) { 1 }
      end

      RSpec.describe "outer" do
        let(:zname) { "a" }
        before { Coupon.gl0(zname) }

        context "nested" do
          include Lets
          it { true }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gl0", nil, "[1]", "Coupon.gl0"]
].freeze
