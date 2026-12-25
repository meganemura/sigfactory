# A controller's variable is one of its view.
# [name, expression, run-time value, target]
SHOP = {
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_shown = @given\n  def given_kept = @given = \"s\"\nend\n",
    "app/controllers/given_controller.rb" => "class GivenController < ActionController::Base\n  helper GivenHelper\n  def show\n    @given = 7\n    render plain: view_context.given_shown.inspect\n  end\nend\n"
  }
}.freeze
CASES = [
  ["A controller's variable is one of its view", "c = GivenController.new; c.instance_variable_set(:@given, 7); c.view_context.given_shown", "7", "GivenHelper#given_shown"]
].freeze
