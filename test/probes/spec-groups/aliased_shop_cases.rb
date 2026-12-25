# A `context` of the project's own that runs its block on another object.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gj0(given) = [given]
      def self.gj1(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => <<~'RUBY',
      require "rspec/rails"
      module Turned
        def turned(*, &run) = Struct.new(:zname).new(1).instance_exec(&run)
        alias context turned
      end
      RSpec.configure { |config| config.extend Turned }
    RUBY
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "turned" do
        def self.zname = "a"
        context "own" do
          [Coupon.gj0(zname)].each { |kept| kept.size }
          [1].each { Coupon.gj1(zname) }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["gj0 aliased", nil, "[1]", "Coupon.gj0"],
  ["gj1 aliased, in a block", nil, "[1]", "Coupon.gj1"]
].freeze
