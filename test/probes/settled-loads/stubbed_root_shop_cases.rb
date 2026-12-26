# frozen_string_literal: true

# A test gives Rails another root, so the script that is loaded may be any
# file, and that one gives the controllers another redirect_to.
SHOP = { "write" => {
  "app/controllers/leaving_controller.rb" => "class LeavingController < ActionController::Base\n  def leave = redirect_to(\"/\")\nend\n",
  "script/reset" => "#!/usr/bin/env ruby\nputs LeavingController.name\n",
  "test/models/reset_probe_test.rb" => "require \"test_helper\"\nclass ResetProbeTest < ActiveSupport::TestCase\n  test(\"reset\") { Rails.stub(:root, Pathname(\"/tmp/other\")) { load Rails.root.join(\"script/reset\").to_s } }\nend\n"
} }.freeze
CASES = [["redirect_to beside a load of a script of another folder", nil, ":late", "LeavingController#leave"]].freeze
