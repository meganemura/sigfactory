# frozen_string_literal: true

# A helper's spec whose matcher makes the view render a partial of a page: no
# call of the text runs `row?`.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\n  def row? = render(\"givens/row\").present?\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"givens/row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "spec/helpers/given_helper_spec.rb" => "RSpec.describe GivenHelper, type: :helper do\n  before { assign(:given, \"seven\") }\n  it(\"shows\") { expect(helper).to be_row }\nend\n"
  }
}.freeze
CASES = [["a matcher that asks the view", nil, "\"seven\"", "GivenHelper#given_of"]].freeze
