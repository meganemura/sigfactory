# A render outside a request takes the variables of the view.
# [name, expression, run-time value, target]
SHOP = {
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_shown = @given\n  def given_kept = @given = \"s\"\nend\n",
    "app/controllers/given_controller.rb" => "class GivenController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/models/given_page.rb" => "class GivenPage\n  def shown = GivenController.render(inline: \"<%= given_shown.inspect %>\", assigns: { given: 7 })\nend\n"
  }
}.freeze
CASES = [
  ["A render outside a request takes the variables of the view", "GivenPage.new.shown.to_i", "7", "GivenHelper#given_shown"]
].freeze
