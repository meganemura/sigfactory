# The view of a helper spec answers another value: the view of the example a hook takes.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [["config/application.rb", "require \"action_cable/engine\"\n", "require \"action_controller/railtie\"\n"]],
  "write" => {
    "app/helpers/parcel_labels_helper.rb" => <<~RUBY,
      module ParcelLabelsHelper
        def parcel_label = "parcel"
      end
    RUBY
    "spec/rails_helper.rb" => <<~RUBY,
      require "rspec/rails"
      module Loud
        def parcel_label = 7
        def self.on(view) = view.singleton_class.define_method(:parcel_label) { 7 }
        module Helper
          def helper = Class.new { def parcel_label = 7 }.new
        end
      end
      RSpec.configure do |config|
        config.infer_spec_type_from_file_location!
        config.before(:each, type: :helper) { |it| allow(it.example_group_instance.helper).to receive(:parcel_label).and_return(7) }
      end
    RUBY
    "spec/helpers/parcel_labels_helper_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe ParcelLabelsHelper, type: :helper do
        let(:shown) { helper.parcel_label }
        it { shown }
      end
    RUBY
  }
}.freeze
CASES = [
  ["the view of the example a hook takes", nil, "7", "Sigfactory::Specs::Group*L3#shown"]
].freeze
