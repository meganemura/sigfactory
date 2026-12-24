# frozen_string_literal: true

# A gem that renders a partial of the app with no controller's action before it: turbo-rails' broadcasts,
# which run `ApplicationController.render`. The gem is found by RUBYLIB=<turbo-rails>/lib. One form a shop (ONLY).
READ = "<%= given_of(@given) %>\n"
base = {
  "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
  "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
  "app/controllers/gifts_controller.rb" => "class GiftsController < ApplicationController\n  def show\n    @given = 7\n    @gift = Gift.new\n  end\nend\n",
  "app/views/gifts/show.html.erb" => "<%= render @gift %>\n",
  "app/views/gifts/_gift.html.erb" => READ
}
model = ->(text) { base.merge("app/models/gift.rb" => "class Gift < ApplicationRecord\n  self.table_name = \"customers\"\n#{text}end\n") }
SEED = "Turbo.signed_stream_verifier_key = \"k\"\nActionCable.server.config.cable = { \"adapter\" => \"test\" }\n$g = Gift.create!(name: 'a', email: 'b')\n"
PAGE = "GiftsController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }"
FORMS = {
  "turbo_right" => [model.(""), PAGE, "7"],
  "turbo_default" => [model.("  def ping = broadcast_replace_to(\"all\")\n"), "$g.ping", "nil"],
  "turbo_declared" => [model.("  broadcasts\n"), "$g.touch; ActiveJob::Base.queue_adapter = :inline; $g.update!(updated_at: Time.at(0))", "nil"],
  "turbo_partial" => [model.("  def ping = broadcast_replace_to(\"all\", partial: \"gifts/gift\")\n"), "$g.ping", "nil"],
  "turbo_channel" => [model.("").merge("app/models/pinger.rb" => "class Pinger\n  def go(gift) = Turbo::StreamsChannel.broadcast_replace_to(\"all\", target: \"x\", renderable: nil, **pick(gift))\n\n  def pick(gift) = { partial: gift.to_partial_path }\nend\n"), "Pinger.new.go($g)", "nil"]
}.freeze
form = ENV.fetch("ONLY", "turbo_right")
files, go, value = FORMS.fetch(form)
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files, "insert" => [["config/application.rb", "require \"action_cable/engine\"", "require \"active_job/railtie\"\nrequire \"action_controller/railtie\"\n"], ["config/application.rb", "Bundler.require", "require \"turbo-rails\"\n"]] }.freeze
CASES = [[form, "$given = :unset; #{go}; $given", value, "GivenHelper#given_of"]].freeze
