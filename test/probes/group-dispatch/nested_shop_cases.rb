# frozen_string_literal: true

# The outer helper runs on the inner group's instance.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [["config/application.rb", "Bundler.require(*Rails.groups)\n", "require \"rspec/expectations\"\n"]],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~SPEC
      require "rails_helper"

      RSpec.describe "basket" do
        let(:shown) { expect(1) }
        let(:amount) { 3 }
        context "with a local expectation" do
          def expect(value) = value
          it { shown; amount }
        end
      end
    SPEC
  }
}.freeze
CASES = [
  ["inherited helper", nil, "1", "Sigfactory::Specs::Group*L3#shown"],
  ["unrelated helper", nil, "3", "Sigfactory::Specs::Group*L3#amount"]
].freeze
