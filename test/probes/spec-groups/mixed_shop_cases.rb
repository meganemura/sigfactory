# A nested group that a module of the project's own answers in.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gi2(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      module Zname
        def zname = 1
      end

      RSpec.describe "outer module" do
        let(:zname) { "a" }
        before { Coupon.gi2(zname) }

        context "nested" do
          prepend Zname
          it { true }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gi2", nil, "[1]", "Coupon.gi2"]
].freeze
