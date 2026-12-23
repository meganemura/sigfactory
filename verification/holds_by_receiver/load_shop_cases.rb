# frozen_string_literal: true

# A task loads a script by a path from the app's root, and the run gives
# LeavingController another redirect_to than the text of the script shows.
# ONLY names the one form the shop holds, since one form can hide another.

SCRIPT = "#!/usr/bin/env ruby\ndef redirect_to(*) = :late\n"
LOAD = "load Rails.root.join(\"script/reset\").to_s"
FORMS = {
  "control" => ["puts 1\n", "#{LOAD}"],
  "module" => [SCRIPT, "#{LOAD}, Late"],
  "module, its own method" => ["def one = :late\n", "#{LOAD}, Late"],
  "config" => ["puts 1\n", "Rails.application.config.define_singleton_method(:root) { Pathname(\"/tmp/other\") }\n  #{LOAD}"],
  "stub_const" => ["puts 1\n", "Object.const_set(:File, Late)\n  load File.expand_path(\"../../script/reset\", __dir__)"]
}.freeze
ONLY = ENV.fetch("ONLY")
script, task = FORMS.fetch(ONLY)
SHOP = { "write" => {
  "app/controllers/late.rb" => "module Late\n  def one = 1\nend\n",
  "app/controllers/leaving_controller.rb" => "class LeavingController < ActionController::Base\n  include Late\n  def leave = #{ONLY == "module, its own method" ? "one" : "redirect_to(\"/\")"}\nend\n",
  "script/reset" => script,
  "lib/tasks/reset.rake" => "task :reset_probe do\n  #{task}\nend\n"
} }.freeze
CASES = [["load: #{ONLY}", nil, ONLY == "control" ? "302" : ":late", "LeavingController#leave"]].freeze
