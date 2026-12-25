# A return before the write leaves the variable nil.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show\n    return if params[:early]\n    @given = 7\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n"
  }
}.freeze
CASES = [
  ["A return before the write leaves the variable nil", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/?early=1\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]
].freeze
