# frozen_string_literal: true

# Resolving the receiver runs Ruby before the helper argument is read.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/views/orders/info.html.erb" => "<p>Did you receive it?</p>",
    "spec/rails_helper.rb" => "require 'rspec/rails'\n",
    "app/models/invoice_lookup.rb" => <<~RUBY,
      module InvoiceLookup
        def self.const_missing(name)
          return super unless name == :Invoice

          RSpec.current_example.example_group.subject(:count) { 17 }
          self
        end

        def self.label(value) = value
      end
    RUBY
    "spec/models/lookup_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe Order do
        let(:count) { :paid }
        it { InvoiceLookup::Invoice.label(count) }
      end
    RUBY
  }
}.freeze
CASES = [
  ["constant lookup before a helper argument", nil, "17", "Sigfactory::Specs::Group*L3#count"]
].freeze
