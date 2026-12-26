# frozen_string_literal: true

# Rails.root is the root of the application's configuration, and a test gives
# that object a root of its own. The script it loads may then be any file.
SHOP = { "write" => {
  "app/controllers/leaving_controller.rb" => "class LeavingController < ActionController::Base\n  def leave = redirect_to(\"/\")\nend\n",
  "script/reset" => "puts LeavingController.name\n",
  "test/models/reset_probe_test.rb" => "require \"test_helper\"\nclass ResetProbeTest < ActiveSupport::TestCase\n  test(\"reset\") { Rails.application.config.define_singleton_method(:root) { Pathname(\"/tmp/other\") }; load Rails.root.join(\"script/reset\").to_s }\nend\n"
} }.freeze
CASES = [["redirect_to beside a load below another root", nil, ":late", "LeavingController#leave"]].freeze
