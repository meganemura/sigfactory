# An object that holds the view and renders the partial on it.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %><%= yield %>\n",
    "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show = @given = \"seven\"\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/models/kept_row.rb" => "class KeptRow\n  def initialize(view) = @view = view\n\n  def show = @view.render(\"givens/row\")\nend\n",
    "app/views/others/show.html.erb" => "<%= KeptRow.new(self).show %>\n"
  }
}.freeze
CASES = [
  ["An object that holds the view and renders the partial on it", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
