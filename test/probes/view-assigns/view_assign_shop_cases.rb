# A view's own `assign` writes the variables it is given.
# [name, expression, run-time value, target]
SHOP = {
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_shown = @given\n  def given_kept = @given = \"s\"\nend\n",
    "app/models/given_page.rb" => "class GivenPage\n  def shown\n    view = ApplicationController.new.view_context\n    view.assign(\"given\" => 7)\n    view.extend(GivenHelper).given_shown\n  end\nend\n"
  }
}.freeze
CASES = [
  ["A view's own `assign` writes the variables it is given", "GivenPage.new.shown", "7", "GivenHelper#given_shown"]
].freeze
