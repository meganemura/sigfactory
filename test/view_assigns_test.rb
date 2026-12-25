# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/view_assigns"

class ViewAssignsTest < Minitest::Test
  def written(line) = Sigfactory::ViewAssigns.written({ "spec/a_spec.rb" => "\n#{line}\n" })

  def test_the_names_that_code_gives_a_view
    {
      "assign(:story, story)" => ["@story"],
      "assign 'story', story" => ["@story"],
      "view.assign(\"story\" => story, tag: 1)" => ["@story", "@tag"],
      "view.send(:assign, { story: story })" => ["@story"],
      "Pages.render(inline: text, assigns: { story:, tag: 1 })" => ["@story", "@tag"],
      "ActionView::Base.new(lookup, { story: 1 }, nil)" => ["@story"]
    }.each { |line, names| assert_equal names.to_h { [_1, "spec/a_spec.rb:2"] }, written(line).sort.to_h, line }
  end

  def test_a_name_that_the_text_does_not_give_may_be_any
    ["assign(name, story)", "view.assign(given)", "view.assign(**given)", "view.assign(name => 1)", "view.assign(\"a\#{name}\" => 1)", "render(inline: text, assigns: given)", "options[:assigns] = given",
     "options[:assigns] ||= given", "def view_assigns = { \"story\" => 1 }", "ActionView::Base.with_empty_template_cache.new(lookup, given, nil)"].each do |line|
      assert_equal({ nil => "spec/a_spec.rb:2" }, written(line), line)
    end
  end

  def test_a_text_that_keeps_variables_back_from_the_view_may_keep_any
    ["private def _protected_ivars = super + [:@story]", "PROTECTED_IVARS << :@story", "AbstractController::Rendering::DEFAULT_PROTECTED_INSTANCE_VARIABLES.merge([:@story])",
     "define_method(:_protected_ivars) { [:@story] }"].each { |line| assert_equal({ nil => "spec/a_spec.rb:2" }, written(line), line) }
  end

  def test_a_read_of_the_names_writes_nothing
    ["assigns(:story)", "assigns[:story]", "controller.view_assigns[\"story\"]", "issue.assign!", "assign", "ActionView::Base.new(lookup)", "{ assign: true }"].each { |line| assert_empty written(line), line }
  end

  def test_assign_taken_as_a_method
    ["method(:assign).call(story: 1)", "[{ story: 1 }].each(&method(:assign))", "rows.each(&:assign)", "alias put assign", "alias_method :put, :assign"].each do |line|
      assert_equal({ nil => "spec/a_spec.rb:2" }, written(line), line)
    end
    # A word that is no method there.
    ["post(:assign, on: :member)", "before_action :assign", "{ assign: true }"].each { |line| assert_empty written(line), line }
  end
end
