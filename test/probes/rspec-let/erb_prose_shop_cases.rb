# frozen_string_literal: true

# A word in prose cannot change a helper.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/views/orders/status.html.erb" => "<p>Did you receive it?</p>",
    "app/models/sample_parcel.rb" => <<~RUBY,
      class SampleParcel
        def self.proc = new
        def binding = :ordinary
      end
    RUBY
    "spec/rails_helper.rb" => "require 'rspec/rails'\n",
    "spec/support/parcel_frame.rb" => "module ParcelFrame\n  FRAME = proc {}.binding\nend\n",
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe Order do
        let(:status) { :paid }
        it do
          SampleParcel.instance_eval { ERB.new("plain").result(proc {}.binding) }
          SampleParcel.proc {}.binding
          callback = proc {}
          callback = SampleParcel.new
          callback.binding
          status
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["ordinary helper beside prose", nil, ":paid", "Sigfactory::Specs::Group*L3#status"]
].freeze
