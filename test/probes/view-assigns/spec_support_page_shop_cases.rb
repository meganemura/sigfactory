# A hook of a support file renders the partial in a helper spec.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def given_shown = tag.b(@given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"givens/row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "spec/helpers/given_helper_spec.rb" => "RSpec.describe GivenHelper, type: :helper do\n  before { assign(:given, \"seven\") }\n  it(\"shows\") { helper.given_shown }\nend\n",
    "spec/support/rows.rb" => "RSpec.configure { |config| config.after(type: :helper) { helper.render(\"givens/row\") } }\n"
  }
}.freeze
CASES = [
  ["A hook of a support file renders the partial in a helper spec", "$given = :unset; view = GivensController.new.tap { _1.request = ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")) }.view_context; view.assign(\"given\" => \"seven\"); view.render(\"givens/row\"); $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
