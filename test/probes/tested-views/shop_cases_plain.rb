# The view that `helper` gives in a helper spec of RSpec Rails, with Rails'
# own methods, the helpers of the app, and its routes.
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
    "spec/helpers/parcel_labels_helper_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe ParcelLabelsHelper, type: :helper do
        let(:shown) { helper.parcel_label }
        let(:counted) { helper.content_tag(:p, "a") }
        let(:path) { helper.order_path(1) }
        it { shown }
      end
    RUBY
  }
}.freeze
CASES = [
  ["the helper the group names", nil, "\"parcel\"", "Sigfactory::Specs::Group*L3#shown"],
  ["a helper of Rails", nil, "(require \"active_support\"; require \"active_support/core_ext/string/output_safety\"; \"<p>a</p>\".html_safe)", "Sigfactory::Specs::Group*L3#counted"],
  ["a route", nil, "\"/orders/1\"", "Sigfactory::Specs::Group*L3#path"]
].freeze
