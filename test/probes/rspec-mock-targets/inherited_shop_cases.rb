# The example can use a different method before the configured adapter.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => <<~HELPER,
      require "rspec/rails"
      require "rspec/mocks"
      module RSpec::Mocks::TargetDelegationClassMethods
        def new(...) = 42
      end
    HELPER
    "spec/models/parcel_spec.rb" => <<~SPEC
      require "rails_helper"
      RSpec.describe "Parcel" do
        def single = allow(:placed)
        def every = allow_any_instance_of(String)
        def message = receive(:placed)
        def plain = 11
        it { single.succ; every.succ; message.matcher_name }
      end
    SPEC
  }
}.freeze
CASES = [
  ["single", nil, "42", "Sigfactory::Specs::Group*L2#single"],
  ["every", nil, "42", "Sigfactory::Specs::Group*L2#every"],
  ["message", nil, "Instance[%w[RSpec::Mocks::Matchers::Receive]]", "Sigfactory::Specs::Group*L2#message"],
  ["plain", nil, "11", "Sigfactory::Specs::Group*L2#plain"]
].freeze
