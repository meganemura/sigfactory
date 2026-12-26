# A concern that writes the variable of a second controller.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show\n    return if params[:early]\n    @given = 7\n    render :show\n  end\nend\n",
    "app/views/givens/show.html.erb" => "x\n",
    "app/views/others/show.html.erb" => "x\n",
    "app/controllers/concerns/given_text.rb" => "module GivenText\n  def write_given = @given = \"s\"\nend\n",
    "app/controllers/others_controller.rb" => "class OthersController < ActionController::Base\n  include GivenText\n  helper GivenHelper\n  def show\n    write_given\n    render :show\n  end\nend\n",
    "app/views/layouts/application.html.erb" => "<%= given_of(@given) %>\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n"
  }
}.freeze
CASES = [
  ["A concern that writes the variable of a second controller", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"s\"", "GivenHelper#given_of"]
].freeze
