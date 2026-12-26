# An alias of a helper that drops the variable.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def drop_given = @given = nil\n  alias clear_given drop_given\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show\n    @given = 7 unless params[:none]\n    @given = nil if params[:none]\n    render layout: false\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<% if @given %><% clear_given %><%= given_of(@given) %><% end %>\n"
  }
}.freeze
CASES = [
  ["An alias of a helper that drops the variable", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]
].freeze
