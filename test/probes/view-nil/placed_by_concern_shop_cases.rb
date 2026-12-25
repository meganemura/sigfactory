# A concern of another controller that renders the partial in an action.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %><%= yield %>\n",
    "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  prepend Rows\n\n  def show = @given = \"seven\"\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/controllers/concerns/rows.rb" => "module Rows\n  def show\n    super\n    render partial: [\"givens\", \"row\"].join(\"/\")\n  end\nend\n",
    "app/views/others/show.html.erb" => "x\n"
  }
}.freeze
CASES = [
  ["A concern of another controller that renders the partial in an action", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
