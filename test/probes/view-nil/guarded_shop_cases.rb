# A guard in a template keeps nil from the read below it.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show\n    return if params[:early]\n    @given = 7\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<% if @given %><%= given_of(@given) %><% end %>\n"
  }
}.freeze
CASES = [
  ["A guard in a template keeps nil from the read below it", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "7", "GivenHelper#given_of"]
].freeze
