# frozen_string_literal: true

# A word in prose cannot change a helper.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/views/orders/status.html.erb" => "<p>Did you receive it?</p>",
    "spec/rails_helper.rb" => "require 'rspec/rails'\n",
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe Order do
        let(:status) { :paid }
        it do
          status
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["ordinary helper beside prose", nil, ":paid", "Sigfactory::Specs::Group*L3#status"]
].freeze
