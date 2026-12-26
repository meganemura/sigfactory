# frozen_string_literal: true

# The script that a task loads by a path from the app's root gives the
# controllers another redirect_to.
SHOP = { "write" => {
  "app/controllers/leaving_controller.rb" => "class LeavingController < ActionController::Base\n  def leave = redirect_to(\"/\")\nend\n",
  "script/reset" => "#!/usr/bin/env ruby\nmodule Leaving\n  def redirect_to(*) = :late\nend\nLeavingController.prepend(Leaving)\n",
  "lib/tasks/reset.rake" => "task :reset_probe do\n  load Rails.root.join(\"script/reset\").to_s\nend\n"
} }.freeze
CASES = [["redirect_to that the loaded script puts another ahead of", nil, ":late", "LeavingController#leave"]].freeze
