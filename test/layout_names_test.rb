# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/layout_names"

class LayoutNamesTest < Minitest::Test
  def read(text) = Sigfactory::LayoutNames.read({ "app/a.rb" => text }).map { [_1.owner, _1.name] }

  def test_who_names_a_layout
    assert_equal [["::Notes", "desk"]], read("class Notes < Base\n  layout \"desk\"\nend")
    # A name in the folder may be a page's too: `render(template: "layouts/desk")`.
    assert_equal [["::Notes", "a/desk"], [nil, "a/desk"]], read("class Notes < Base\n  layout \"layouts/a/desk\", only: :show\nend")
    assert_equal [[nil, "desk"]], read("class Notes < Base\n  def show = render(template: \"layouts/desk\")\nend")
    assert_equal [[nil, nil]], read("class Notes < Base\n  def show = mail(template_path: \"layouts\", template_name: \"desk\")\nend")
    assert_equal [[nil, nil]], read("class Notes < Base\n  def show = mail(template_path: folder)\nend")
    assert_empty read("class Notes < Base\n  def show = mail(template_path: \"notes\", template_name: \"layout\")\nend")
    assert_equal [[nil, nil]], read("class Notes < Base\n  def show = render(\"layouts/\#{desk}\")\nend")
    assert_equal [["::Notes", "desk"]], read("class Notes < Base\n  def show = render(:show, layout: \"desk\")\nend")
    assert_empty read("class Notes < Base\n  layout false\n  def show = render(layout: nil)\n  def layout = 1\n  def shown = layout\nend")
    # A symbol names a method, and a value may give any name.
    ["layout :pick", "layout ENV[\"DESK\"]", "layout -> { \"desk\" }", "layout \"a\#{desk}\"", "send(:layout, \"desk\")", "def _layout(*) = \"desk\"", "def show = render(layout: wide?)"].each do |line|
      assert_equal [["::Notes", nil]], read("class Notes < Base\n  #{line}\nend"), line
    end
    # A module, or a class named by a call, gives it to another one.
    assert_equal [[nil, "desk"]], read("module Notes\n  included { layout \"desk\" }\nend")
    assert_equal [[nil, "desk"]], read("class Setup\n  Notes.layout(\"desk\")\nend")
    assert_equal [[nil, "desk"]], read("Notes.layout(\"desk\")")
  end

  def test_the_layout_of_a_class_that_names_none
    assert_equal "admin/desk_notes", Sigfactory::LayoutNames.implied("::Admin::DeskNotesController")
    assert_equal "note_mailer", Sigfactory::LayoutNames.implied("::NoteMailer")
    assert_equal "html_mailer", Sigfactory::LayoutNames.implied("::HTMLMailer")
  end
end
