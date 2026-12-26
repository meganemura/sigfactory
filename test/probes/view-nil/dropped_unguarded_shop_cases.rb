# A helper that drops the variable of a render that always writes it.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def drop_given = @given = nil\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show\n    @given = 7\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<% drop_given %><%= given_of(@given) %>\n"
  }
}.freeze
CASES = [
  ["A helper that drops the variable of a render that always writes it", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]
].freeze
