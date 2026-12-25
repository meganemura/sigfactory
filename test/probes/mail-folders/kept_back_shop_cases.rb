# frozen_string_literal: true

# A controller keeps the variable from its view by the names that Rails leaves out.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  def show = @given = 7\n  private def _protected_ivars = super + [:@given]\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n"
  }
}.freeze
CASES = [
  ["a variable that the controller keeps from its view", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]
].freeze
