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
