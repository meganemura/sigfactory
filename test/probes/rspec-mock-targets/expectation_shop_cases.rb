# The example can use a different method before the configured adapter.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => <<~HELPER,
      require "rspec/rails"
      require "rspec/mocks"
      module ParcelMatchers
        def allow(_) = 53
        def allow_any_instance_of(_) = 59
        def receive(_) = 61
      end
      RSpec.configure { |c| c.expect_with :rspec, ParcelMatchers }
    HELPER
    "spec/models/parcel_spec.rb" => <<~SPEC
      require "rails_helper"
      RSpec.describe "Parcel" do
        def single = allow(:placed)
        def every = allow_any_instance_of(String)
        def message = receive(:placed)
        def plain = 11
        it { single.succ; every.succ; message.succ }
      end
    SPEC
  }
}.freeze
CASES = [
  ["single", nil, "53", "Sigfactory::Specs::Group*L2#single"],
  ["every", nil, "59", "Sigfactory::Specs::Group*L2#every"],
  ["message", nil, "61", "Sigfactory::Specs::Group*L2#message"],
  ["plain", nil, "11", "Sigfactory::Specs::Group*L2#plain"]
].freeze
