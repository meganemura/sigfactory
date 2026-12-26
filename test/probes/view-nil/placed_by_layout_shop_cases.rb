# A page that takes the partial as the layout of a block.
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
    "app/helpers/rows_helper.rb" => "module RowsHelper\n  def around(name, &block) = render(layout: name, &block)\nend\n",
    "app/views/others/show.html.erb" => "<%= around([\"givens\", \"row\"].join(\"/\")) do %>x<% end %>\n"
  }
}.freeze
CASES = [
  ["A page that takes the partial as the layout of a block", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
