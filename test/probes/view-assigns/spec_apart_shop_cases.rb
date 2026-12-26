# A helper spec that renders nothing assigns a value of another class.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def given_shown = tag.b(@given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"givens/row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "spec/helpers/given_helper_spec.rb" => "RSpec.describe GivenHelper, type: :helper do\n  before { assign(:given, \"seven\") }\n  it(\"shows\") { expect(helper.given_shown).to include(\"seven\") }\nend\n"
  }
}.freeze
CASES = [
  ["A helper spec that renders nothing assigns a value of another class", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "7", "GivenHelper#given_of"]
].freeze
