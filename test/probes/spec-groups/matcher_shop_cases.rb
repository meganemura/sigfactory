# The block of a matcher runs on the matcher, and of a method that RSpec defines there.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gl1(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "a matcher" do
        let(:zname) { "a" }
        RSpec::Matchers.define :zz do
          def zname = 1
          match { |_| Coupon.gl1(zname) }
        end
        it { expect(1).to zz }
      end
    RUBY
  }
}.freeze
CASES = [
  ["gl1", nil, "[1]", "Coupon.gl1"]
].freeze
