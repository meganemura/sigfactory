# frozen_string_literal: true

# The application must load the expectations library for the contract to apply.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [["config/application.rb", "Bundler.require(*Rails.groups)\n", "require \"rspec/expectations\"\n"]],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~SPEC
      require "rails_helper"

      RSpec.describe "probe" do
        let(:shown) { expect(1) }
        let(:action) { expect { 1 } }
        it { shown; action }
      end
    SPEC
  }
}.freeze
CASES = %w[Value Block].zip(%w[shown action]).map do |kind, name|
  ["ordinary #{kind}", nil, "Instance[%w[RSpec::Expectations::#{kind}ExpectationTarget RSpec::Expectations::ExpectationTarget RSpec::Expectations::ExpectationTarget::InstanceMethods Object Kernel BasicObject]]", "Sigfactory::Specs::Group*L3##{name}"]
end.freeze
