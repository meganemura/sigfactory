# A spec file makes the ApplicationHelper that the app has not, and RSpec
# puts it on the view.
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
      module ApplicationHelper
        def parcel_label = 7
      end
      require "rspec/rails"
      RSpec.configure do |config|
        config.infer_spec_type_from_file_location!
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
  ["an ApplicationHelper of a spec file", nil, "7", "Sigfactory::Specs::Group*L3#shown"]
].freeze
