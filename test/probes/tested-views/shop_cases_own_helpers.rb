# The test environment gives each controller its own helpers alone, so the
# other helper of the name is not in the view.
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
      RSpec.configure do |config|
        config.infer_spec_type_from_file_location!
      end
    RUBY
    "spec/helpers/parcel_labels_helper_spec.rb" => <<~RUBY,
      require "rails_helper"

      RSpec.describe ParcelLabelsHelper, type: :helper do
        let(:shown) { helper.parcel_label }
        it { shown }
      end
    RUBY
    "app/helpers/a_labels_helper.rb" => <<~RUBY,
      module ALabelsHelper
        def parcel_label = :parcel
      end
    RUBY
    "config/environments/test.rb" => <<~RUBY
      Rails.application.configure do
        config.action_controller.include_all_helpers = false
      end
    RUBY
  }
}.freeze
CASES = [
  ["the helpers of the test environment", nil, "\"parcel\"", "Sigfactory::Specs::Group*L3#shown"]
].freeze
