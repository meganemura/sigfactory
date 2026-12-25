# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/spec_views"

class SpecViewsTest < Minitest::Test
  SPEC = "spec/helpers/desk_helper_spec.rb"

  # The specs that render nothing, for a helper spec with a body, the body of
  # the app's helper, and more texts. The modules that a view has are those
  # whose name ends in Helper.
  def still(body = "assign(:desk, 1)\nexpect(helper.shown).to eq(1)", helper: "def shown = tag.b(@desk)", more: {})
    texts = { SPEC => "RSpec.describe DeskHelper, type: :helper do\n  it(\"shows\") do\n#{body}\n  end\nend\n", "app/helpers/desk_helper.rb" => "module DeskHelper\n#{helper}\nend\n" }.merge(more)
    Sigfactory::SpecViews.still(texts, Sigfactory::Redefined.definitions(texts)) { |name| name.end_with?("Helper", "::Base") }.to_a
  end

  def test_a_spec_that_only_calls_helpers_that_render_nothing
    assert_equal [SPEC], still
    [
      "assign(:desk, 1)\nhelper.send(:shown)",
      "assign(:desk, 1)\nview.shown\nself.helper.shown",
      "helper.assign(:desk, 1)\nhelper.shown { |row| row }",
      "assign(:desk, 1)\nallow(helper).to receive(:seat).and_return(2)\nhelper.shown",
      "assign(:desk, create(:desk))\nexpect(helper.shown).to eq(link_to(\"a\", desk_path(1)))"
    ].each { |body| assert_equal [SPEC], still(body), body }
    [
      "def shown = link_to(@desk, desk_path(@desk))",
      "def shown = seat\ndef seat = safe_join([tag.b(1), capture { concat(@desk) }])",
      "def shown(n = 1) = n.zero? ? 1 : shown(n - 1)",
      "def shown = [1].map(&method(:seat))\ndef seat(one) = one"
    ].each { |helper| assert_equal [SPEC], still(helper:), helper }
    # A line that names neither a method nor a class is none of the view's.
    assert_equal [SPEC], still(more: { "app/models/page.rb" => "class Page\n  def of(rows, way) = rows.public_send(way, 1)\nend\n", "config/application.rb" => "Dir[\"x/*.rb\"].each { load _1 }\n" })
    # The defs of a module of the app stand for a prepend of it.
    ahead = { "config/initializers/totals.rb" => "module Totals\n  def total = super + 1\nend\n\nLibrary::Base.prepend(Totals)\n" }
    assert_equal [SPEC], still(more: ahead)
    assert_empty still(more: ahead.transform_values { _1.sub("def total = super + 1", "def tag = render(:new)") })
    assert_empty still(more: ahead.transform_values { _1.sub("Library::Base.prepend(Totals)", "Library::Base.prepend(Library::Totals)") })
    # A controller renders on a view of its own.
    controller = { "app/controllers/desks_controller.rb" => "class DesksController < ApplicationController\n  def create = render(:new)\n  def shown = render(:new)\nend\n" }
    assert_equal [SPEC], still("assign(:desk, create(:desk))\nhelper.shown", more: controller)
  end

  def test_a_spec_whose_view_may_render
    [
      "assign(:desk, 1)\nrender",
      "assign(:desk, 1)\nrender(partial: \"desks/desk\")",
      "assign(:desk, 1)\nhelper.render(\"desks/desk\")",
      "assign(:desk, 1)\nhelper.public_send(:render, \"desks/desk\")",
      "assign(:desk, 1)\nhelper.public_send(name)",
      "assign(:desk, 1)\nshow(helper)",
      "assign(:desk, 1)\nDesk.new.shown(self)",
      "assign(:desk, 1)\npage = helper\npage.shown",
      "assign(:desk, 1)\nhelper.tap { |page| page.render(\"desks/desk\") }",
      "assign(:desk, 1)\nhelper.instance_eval { render(\"desks/desk\") }",
      "assign(:desk, 1)\nhelper.method(:shown).call",
      "assign(:desk, 1)\npublic_send(:helper).shown",
      "assign(:desk, 1)\nallow(helper).to receive(:shown).and_call_original\nhelper.shown",
      "assign(:desk, 1)\nhelper.unheard_of",
      "assign(:desk, 1)\nhelper.form_with(model: 1) { }",
      "def assign(name, value) = Desk.view.assign(name => value)\nassign(:desk, 1)",
      "def helper = Desk.view\nassign(:desk, 1)\nhelper.shown",
      "assign(:desk, 1)\ndef helper.seat = render(\"desks/desk\")\nhelper.shown",
      "assign(:desk, 1)\neval(\"render\")",
      # A matcher calls a method of the view that the text does not write as a call.
      "assign(:desk, 1)\nexpect(helper).to be_shown",
      "assign(:desk, 1)\nexpect(helper).not_to have_seat",
      "assign(:desk, 1)\nexpect(helper).to have_attributes(shown: 1)",
      "assign(:desk, 1)\nexpect(helper).to(satisfy { |page| page.shown })",
      "assign(:desk, 1)\nexpect(helper).to show_the_desk",
      "assign(:desk, 1)\nexpect(helper).to ShowsDesk.new",
      "assign(:desk, 1)\n@_view.shown",
      # A view of the spec's own.
      "page = DesksController.new.view_context\npage.assign(desk: 1)\npage.shown"
    ].each { |body| assert_empty still(body), body }
  end

  def test_a_helper_that_may_render
    [
      "def shown = render(\"desks/desk\")",
      "def shown = seat\ndef seat = capture { render(\"desks/desk\") }",
      "def shown = send(@name)",
      "def shown = Seat.new(self).shown",
      "def shown = Seat.new(binding).shown",
      "def shown = instance_exec(&@block)",
      "def shown = [\"desks/desk\"].map(&method(:render))",
      "def shown = turbo_frame(1)",
      "def shown = tag.b(1)\ndef tag = render(\"desks/desk\")",
      "def shown = link_to(1, 2)\ndef url_for(*) = render(\"desks/desk\")",
      "def shown = 1\nalias_method :shown, :render",
      "def seat = render(\"desks/desk\")\nalias shown seat",
      "define_method(:shown) { render(\"desks/desk\") }",
      "def shown = 1\n%w[shown].each { |name| define_method(name) { render(\"desks/desk\") } }",
      "def shown = 1\nNAMES.each { |name| define_method(name) { render(\"desks/desk\") } }",
      "def shown = 1\nNAMES.each { |name| define_method(\"sho\#{name}\") { render(\"desks/desk\") } }",
      "delegate :shown, to: :controller",
      "def shown = super",
      "def shown = tag.b(1)\ndef method_missing(*) = render(\"desks/desk\")"
    ].each { |helper| assert_empty still(helper:), helper }
  end

  def test_code_of_another_file_that_may_run_in_the_examples
    {
      "spec/support/pages.rb" => "RSpec.configure { |c| c.after { render(\"desks/desk\") } }",
      "spec/support/shown.rb" => "RSpec.shared_context(\"shown\") { after { helper.render(\"desks/desk\") } }",
      "spec/other_spec.rb" => "RSpec.shared_examples(\"shown\") { after { render(\"desks/desk\") } }",
      "spec/rails_helper.rb" => "module Shown\n  def shown = helper.then { |page| page.render(\"desks/desk\") }\nend",
      "test/test_helper.rb" => "class ActionView::Base\n  def shown = render(\"desks/desk\")\nend",
      "app/helpers/seat_helper.rb" => "module SeatHelper\n  def shown = render(\"desks/desk\")\nend"
    }.each { |path, text| assert_empty still(more: { path => text }), path }
    # A module that only the spec includes.
    pages = { "app/services/page_text.rb" => "module PageText\n  def page_text = render(partial: \"desks/desk\")\nend\n" }
    assert_empty still("extend PageText\nassign(:desk, 1)\npage_text", more: pages)
    assert_equal [SPEC], still(more: pages)
    # A test whose parent is in another file.
    child = "test/helpers/desk_test.rb"
    text = "class DeskTest < %s\n  test(\"shows\") { view.assign(desk: 1) }\nend\n"
    assert_includes still(more: { child => format(text, "ActionView::TestCase") }), child
    refute_includes still(more: { child => format(text, "PageTest") }), child
    # An example of its own, and support that leaves the view alone.
    more = { "spec/views/desk_spec.rb" => "RSpec.describe(\"desks\") { it { render } }", "spec/rails_helper.rb" => "RSpec.configure { |c| c.before { Desk.clear } }", "spec/support/sign_in.rb" => "module SignIn\n  def sign_in(one) = post(\"/session\", one)\nend" }
    assert_equal [SPEC], still(more:)
  end
end
