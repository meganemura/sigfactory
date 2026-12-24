# frozen_string_literal: true

# Specs that write a page's variable and seem to render nothing (rule 13).
# In each form but the right ones, the spec's view renders the page's partial, so `given_of` is given "seven".
# One form a shop (ONLY). quiet_spec_truth.rb runs each spec with rspec-rails.
HELPER = "module GivenHelper\n  def given_of(given) = ($given = given)\n  def given_label = content_tag(:b, \"a\")\n%s\nend\n"
SPEC = "RSpec.describe GivenHelper, type: :helper do\n  before { assign(:given, \"seven\") }\n%s\nend\n"
base = lambda do |helper, spec, more = {}|
  {
    "app/helpers/given_helper.rb" => format(HELPER, helper),
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"givens/row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "spec/helpers/given_helper_spec.rb" => format(SPEC, spec)
  }.merge(more)
end
row = "  def given_row = render(\"givens/row\")"
shown = "it(\"shows\") { expect(helper).to %s }"
FORMS = {
  "right" => [base.("", "  it(\"shows\") { expect(helper.given_label).to include(\"a\") }"), "7"],
  # The method is there and is not called.
  "right_row" => [base.(row, "  it(\"shows\") { expect(helper.given_label).to include(\"a\") }"), "7"],
  # A matcher calls a method of the view that the text does not write as a call.
  "be" => [base.("  def row? = render(\"givens/row\").present?", format(shown, "be_row"))],
  "have" => [base.("  def has_row? = render(\"givens/row\").present?", format(shown, "have_row"))],
  "attributes" => [base.(row, format(shown, "have_attributes(given_row: /seven/)"))],
  "satisfy" => [base.(row, format(shown, "(satisfy { |page| page.given_row.present? })"))],
  "satisfy_render" => [base.("", format(shown, "(satisfy { |page| page.render(\"givens/row\").present? })"))],
  "matcher" => [base.(row, "  matcher(:show_row) { match { |page| page.given_row.present? } }\n  #{format(shown, "show_row")}")],
  "matcher_support" => [base.(row, format(shown, "show_row"), "spec/support/show_row.rb" => "RSpec::Matchers.define(:show_row) { match { |page| page.given_row.present? } }\n")],
  "matcher_class" => [base.(row, format(shown, "ShowsRow.new"), "spec/support/shows_row.rb" => "class ShowsRow\n  def matches?(page) = page.given_row.present?\n  def description = \"shows\"\nend\n")],
  # The view by its variable.
  "variable" => [base.("", "  it(\"shows\") { helper; @_view.render(\"givens/row\") }")],
  # A module of the app that only the spec includes.
  "module_of_lib" => [base.("", "  include PageText\n  it(\"shows\") { page_text }", "app/services/page_text.rb" => "module PageText\n  def page_text = render(partial: \"givens/row\")\nend\n")],
  # A view that is not the example group's.
  "own_view" => [base.("", "").merge("spec/helpers/given_helper_spec.rb" => "RSpec.describe GivenHelper do\n  let(:page) { GivensController.new.tap { _1.request = ActionDispatch::TestRequest.create }.view_context }\n  before { page.assign(\"given\" => \"seven\") }\n  it(\"shows\") { page.render(\"givens/row\") }\nend\n")],
  "own_view_method" => [base.(row, "").merge("spec/helpers/given_helper_spec.rb" => "RSpec.describe GivenHelper do\n  let(:page) { GivensController.new.tap { _1.request = ActionDispatch::TestRequest.create }.view_context }\n  before { page.assign(\"given\" => \"seven\") }\n  it(\"shows\") { page.given_row }\nend\n")],
  # A test class whose parent, in another test file, renders.
  "parent_test" => [base.("", "").tap { _1.delete("spec/helpers/given_helper_spec.rb") }.merge(
    "test/helpers/page_test.rb" => "class PageTest < ActionView::TestCase\n  helper GivenHelper\n  def shown = render(partial: \"givens/row\")\nend\n",
    "test/helpers/given_helper_test.rb" => "require_relative \"page_test\"\n\nclass GivenHelperTest < PageTest\n  test(\"shows\") do\n    view.assign(\"given\" => \"seven\")\n    shown\n  end\nend\n"
  )],
  "parent_test_right" => [base.("", "").tap { _1.delete("spec/helpers/given_helper_spec.rb") }.merge(
    "test/helpers/given_helper_test.rb" => "class GivenHelperTest < ActionView::TestCase\n  test(\"shows\") do\n    view.assign(\"given\" => \"seven\")\n    view.given_label\n  end\nend\n"
  ), "7"]
}.freeze
one = ENV["ONLY"]
if one
  files, value = FORMS.fetch(one)
  SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files }.freeze
  CASES = [["quiet_#{one}", value || "\"seven\"", value || "\"seven\"", "GivenHelper#given_of"]].freeze
end
