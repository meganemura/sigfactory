# An object of the app that calls the view's helper.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def drop_given = @given = nil\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show\n    @given = 7 unless params[:none]\n    @given = nil if params[:none]\n    render layout: false\n  end\nend\n",
    "app/views/givens/show.html.erb" => "<% if @given %><% GivenDropper.new(self).call %><%= given_of(@given) %><% end %>\n",
    "app/models/given_dropper.rb" => "class GivenDropper\n  def initialize(view)\n    @view = view\n  end\n\n  def call = @view.drop_given\nend\n"
  }
}.freeze
CASES = [
  ["An object of the app that calls the view's helper", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]
].freeze
