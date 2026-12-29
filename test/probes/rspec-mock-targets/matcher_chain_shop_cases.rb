# The targets share a constructor. The matcher has its own.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => <<~HELPER,
      require "rspec/rails"
      RSpec.configure { |c| c.mock_with :rspec }
    HELPER
    "spec/models/parcel_spec.rb" => <<~SPEC
      require "rails_helper"
      RSpec.describe "Parcel" do
        before { receive(:price).class.stub_chain(:new).and_return(42) }
        def single = allow(:placed)
        def every = allow_any_instance_of(String)
        def message = receive(:placed)
        def plain = 11
        it { single.expression; every.expression; message.succ }
      end
    SPEC
  }
}.freeze
CASES = [
  ["single", nil, "Instance[%w[RSpec::Mocks::AllowanceTarget]]", "Sigfactory::Specs::Group*L2#single"],
  ["every", nil, "Instance[%w[RSpec::Mocks::AnyInstanceAllowanceTarget]]", "Sigfactory::Specs::Group*L2#every"],
  ["message", nil, "42", "Sigfactory::Specs::Group*L2#message"],
  ["plain", nil, "11", "Sigfactory::Specs::Group*L2#plain"]
].freeze
