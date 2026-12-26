# A variable of a helper spec is one of its view.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_shown = @given\n  def given_kept = @given = \"s\"\nend\n",
    "spec/helpers/given_helper_spec.rb" => "RSpec.describe GivenHelper, type: :helper do\n  before { @given = 7 }\n  it(\"shows\") { expect(helper.given_shown).to eq(7) }\nend\n"
  }
}.freeze
CASES = [
  ["A variable of a helper spec is one of its view", "view = ApplicationController.new.view_context; view.assign(\"given\" => 7); view.extend(GivenHelper).given_shown", "7", "GivenHelper#given_shown"]
].freeze
