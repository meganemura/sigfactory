# A constructor can be replaced through the class of a previous result.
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
        before { allow(allow(:item).class).to receive(:new).and_return(42) }
        def single = allow(:item)
        def plain = 11
        it { single.succ }
      end
    SPEC
  }
}.freeze
CASES = [
  ["single", nil, "42", "Sigfactory::Specs::Group*L2#single"],
  ["plain", nil, "11", "Sigfactory::Specs::Group*L2#plain"]
].freeze
