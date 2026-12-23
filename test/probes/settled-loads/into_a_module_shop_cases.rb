# frozen_string_literal: true

# A load with a module gives the module the methods that the script defines
# at its top, in place of Object.
SHOP = { "write" => {
  "app/controllers/late.rb" => "module Late\n  def one = 1\nend\n",
  "app/controllers/leaving_controller.rb" => "class LeavingController < ActionController::Base\n  include Late\n  def leave = one\nend\n",
  "script/reset" => "def one = :late\n",
  "lib/tasks/reset.rake" => "task :reset_probe do\n  load Rails.root.join(\"script/reset\").to_s, Late\nend\n"
} }.freeze
CASES = [["a method that a script gives a module", nil, ":late", "LeavingController#leave"]].freeze
