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

  # A load of each file of a folder names none of them. The text does not say
  # which folders such a list can reach, so a file of another folder counts.
  def test_a_file_where_tools_write_counts_once_a_text_runs_files_it_does_not_name
    listed = %w[tmp/made/one.rb tmp/made/one.rules tmp/other/two.rules]
    unlisted = %w[tmp/local_secret.txt log/made.log node_modules/made/gen.rules]
    Dir.mktmpdir do |root|
      write = lambda do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
      end
      (listed + unlisted).each { write.(_1, "Box.new\n") }
      texts = lambda do |code|
        write.("lib/box.rb", code)
        Sigfactory::Workspace.new(root).send(:other_texts, ["lib/box.rb"]).keys.sort
      end
      ["Dir['tmp/made/*'].each { |file| require file }", "Dir['tmp/made/*'].each { load _1 }", "Dir['tmp/made/*'].each(&method(:load))", "Dir.each_child('tmp/made') { Kernel.send('load', _1) }",
       "instance_eval(File.read(path('tmp/made')))", "loader.push_dir('tmp/made')", "import(*Dir['tmp/made/*'])", "require \"tmp/made/\#{name}\"", "alias run load; run('tmp/made/' + name)"].each do |code|
        assert_equal listed, texts.(code), code
      end
      ["require 'set'", "require_relative '../config/boot'", "require File.expand_path('../config/boot', __dir__)", "require \"\#{root}/lib/boot\"", "load Rails.root.join('lib', 'boot.rake').to_s",
       "YAML.load(text)", "orders.load", "Order.import(rows)", "params.require(:order)", "gem 'box', require: false", "Box.class_eval { made }", "autoload :Box, 'made/boot'"].each do |code|
        assert_empty texts.(code), code
      end
    end
  end

  # The checked command writes copies of the app's files into a folder. A copy
  # that says what its file says now adds nothing. One of an older text, and a
  # file that someone put beside the copies, run what no file of the app shows
  # once a program loads them.
  def test_only_a_copy_that_says_what_its_file_says_is_left_out
    Dir.mktmpdir do |root|
      write = lambda do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
      end
      %w[box lid].each do |name|
        write.("lib/#{name}.rb", "#{name.capitalize}.new\n")
        write.("out/noted/lib/#{name}.rb", "#{name.capitalize}.new # noted\n")
      end
      noted = %w[box lid].map do |name|
        { "path" => "lib/#{name}.rb", "text" => "noted/lib/#{name}.rb", "original" => Digest::SHA256.hexdigest("#{name.capitalize}.new\n"),
          "digest" => Digest::SHA256.hexdigest("#{name.capitalize}.new # noted\n") }
      end
      write.("out/templates.json", JSON.generate("noted" => noted))
      write.("out/calls.json", %({"version":1,"files":[]}\n))
      app = %w[lib/box.rb lib/lid.rb]
      texts = -> { Sigfactory::Workspace.new(root).send(:other_texts, app).keys.sort }
      assert_empty texts.()

      write.("out/extra.rb", "Lid.new\n")
      assert_equal %w[out/extra.rb], texts.()

      write.("lib/lid.rb", "Lid.new(1)\n")
      write.("out/noted/lib/box.rb", "Box.new(1) # noted\n")
      assert_equal %w[out/extra.rb out/noted/lib/box.rb out/noted/lib/lid.rb], texts.()

      workspace = Sigfactory::Workspace.new(root)
      workspace.replacing(File.join(root, "out"))
      assert_empty workspace.send(:other_texts, app), "the command deletes the folder before it writes it"

      write.("out/calls.json", %({"version":1,"files":[]}; Box.new\n))
      assert_includes texts.(), "out/calls.json"
    end
  end
end
