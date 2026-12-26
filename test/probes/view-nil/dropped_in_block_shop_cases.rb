# A helper that drops the variable and then yields.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def without_given\n    @given = nil\n    yield\n  end\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show\n    @given = 7 unless params[:none]\n    @given = nil if params[:none]\n    render layout: false\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<% if @given %><% without_given do %><%= given_of(@given) %><% end %><% end %>\n"
  }
}.freeze
CASES = [
  ["A helper that drops the variable and then yields", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]
].freeze
