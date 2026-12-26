# frozen_string_literal: true

# The name of a partial is changed in place before the page renders it.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    @above = \"givens/\"\n    @above << \"row\"\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "app/views/others/show.html.erb" => "<%= render @above %>\n"
  }
}.freeze

CASES = [
  ["A name changed in place", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
