# A support file gives the base of every controller a helper, which answers
# ahead of Rails' own.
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
      module OddTags
        def content_tag(*) = 7
      end
      require "rspec/rails"
      RSpec.configure do |config|
        config.infer_spec_type_from_file_location!
      end
      ActionController::Base.helper(OddTags)
    RUBY
    "spec/helpers/parcel_labels_helper_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe ParcelLabelsHelper, type: :helper do
        let(:shown) { helper.content_tag(:p, "a") }
        it { shown }
      end
    RUBY
  }
}.freeze
CASES = [
  ["a helper of the base in a support file", nil, "7", "Sigfactory::Specs::Group*L3#shown"]
].freeze
