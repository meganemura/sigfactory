# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class ChangeSourcesTest < Minitest::Test
  def test_only_ruby_removals_can_cancel_new_ruby_lines
    Dir.mktmpdir do |root|
      git = ->(*args) { assert system("git", "-C", root, *args) }
      git.call("init", "-q")
      FileUtils.mkdir_p(File.join(root, "sig/sigfactory"))
      File.write(File.join(root, "sig/sigfactory/app.rbs"), "class App\nend\n")
      query = "def query = params[:q]\n"
      moved = "def name = params[:q]\n"
      File.write(File.join(root, "notes.md"), query)
      File.write(File.join(root, "old.rb"), moved)
      File.write(File.join(root, "boot.ru"), "def boot = 1\n")
      git.call("add", "-A")
      git.call("-c", "user.name=Shop", "-c", "user.email=shop@example.com", "-c", "commit.gpgsign=false", "commit", "-qm", "base")
      File.rename(File.join(root, "old.rb"), File.join(root, "name.rb"))
      File.write(File.join(root, "another.rb"), "class Another\n  #{moved}end\n")
      pending = Sigfactory::Change.since(root, "HEAD")
      assert_equal Set[1, 2, 3], pending.added.fetch("another.rb")
      assert_empty pending.added.fetch("name.rb")
      File.rename(File.join(root, "name.rb"), File.join(root, "old.rb"))
      File.unlink(File.join(root, "another.rb"))
      git.call("mv", "notes.md", "query.rb")
      git.call("mv", "old.rb", "name.rb")
      File.write(File.join(root, "second.rb"), "class Second\n  #{moved}end\n")
      git.call("add", "second.rb")
      staged = Sigfactory::Change.since(root, "HEAD")
      assert_equal Set[1], staged.added.fetch("query.rb")
      assert_equal Set[1, 2, 3], staged.added.fetch("second.rb")
      assert_empty staged.added.fetch("name.rb", Set.new)
      git.call("mv", "query.rb", "notes.md")
      git.call("mv", "name.rb", "old.rb")

      %w[notes.md old.rb boot.ru].each { File.unlink(File.join(root, _1)) }
      File.write(File.join(root, "new.rb"), query + moved)
      File.write(File.join(root, "new.rake"), "def task = 2\n")
      change = Sigfactory::Change.since(root, "HEAD")
      assert_equal Set[1], change.added.fetch("new.rb")
      refute change.ruby_before({ "new.rake" => "def task = 2" }).key?("new.rake")
      assert_equal "def boot = 1\n", change.ruby_before({}).fetch("boot.ru")
    end
  end
end
