# frozen_string_literal: true

require "test_helper"

# The files that the check leaves out and that can still run in the app. A
# rule that asks who else calls a method rests on this list, so what it leaves
# out is taken to call nothing.
class OtherTextsTest < Minitest::Test
  def test_every_file_of_the_app_with_code_is_read_and_no_installed_gem
    read = %w[config/initializers/box.rb db/seeds.rb vendor/crating/caller.rb vendor/gems/kit/lib/kit.rb public/later.rb lib/tasks/box.rake Rakefile bin/box config/tagged.yml lib/box.rules]
    read << "vendor/crating/late box.rules"
    left = %w[vendor/bundle/ruby/3.4.0/gems/rack-3.2.9/lib/rack.rb node_modules/box/gen.rb tmp/box.rb log/box.rb app/models/box.rb config/plain.yml README.md]
    Dir.mktmpdir do |root|
      (read + left).each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        text = { "config/tagged.yml" => "box: !ruby/object:Box {}\n", "config/plain.yml" => "box: 1\n", "README.md" => "# Box\n\nIt holds things.\n" }
        File.write(File.join(root, path), text.fetch(path, "Box.new\n"))
      end
      assert_equal read.sort, Sigfactory::Workspace.new(root).send(:other_texts, ["app/models/box.rb"]).keys.sort
    end
  end

  # The templates and checked commands write copies of the app's files into a
  # folder. A copy runs nowhere, whatever the app names it.
  def test_a_folder_that_sigfactory_wrote_for_another_tool_is_left_out
    Dir.mktmpdir do |root|
      { "lib/box.rb" => "require 'lid'\n", "tmp/lid.rb" => "Lid.new\n", "tmp/out/noted/lid.rb" => "Lid.new\n", "tmp/out/templates.json" => "{}\n",
        "tmp/out/calls.json" => %({"version":1,"files":[]}\n), "docs/api/lid.rb" => "Lid.new\n", "docs/api/calls.json" => "{}\n" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
      end
      assert_equal %w[docs/api/lid.rb lib/box.rb tmp/lid.rb], Sigfactory::Workspace.new(root).send(:other_texts, []).keys.sort
    end
  end
end
