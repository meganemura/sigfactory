# frozen_string_literal: true

# A task and a test load a script of the app that gives no method another
# body, by a path from the app's root. The type of a library's method stays.
SHOP = { "write" => {
  "app/controllers/leaving_controller.rb" => "class LeavingController < ActionController::Base\n  def leave = redirect_to(\"/\")\nend\n",
  "script/reset" => "#!/usr/bin/env ruby\nputs LeavingController.name\n",
  "lib/tasks/reset.rake" => "task :reset_probe do\n  load Rails.root.join(\"script/reset\").to_s\nend\n",
  "test/models/reset_probe_test.rb" => "require \"test_helper\"\nclass ResetProbeTest < ActiveSupport::TestCase\n  test(\"reset\") { load File.expand_path(\"../../script/reset\", __dir__) }\nend\n"
} }.freeze
CASES = [["redirect_to beside a load of a script", nil, "302", "LeavingController#leave"]].freeze
