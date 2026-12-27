# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class RbsPreviewTest < Minitest::Test
  def test_no_preview_unless_requested
    progress = Sigfactory::RbsProgress.new(StringIO.new, nil)
    progress.preview { flunk "an ordinary run must not render an extra set of signatures" }
  end

  def test_the_writer_and_the_final_signatures_are_untouched
    skip unless Process.respond_to?(:fork)

    Dir.mktmpdir do |dir|
      err = StringIO.new
      workspace = Sigfactory::Workspace.new(dir)
      progress = Sigfactory::RbsProgress.new(err, workspace, preview: true)
      rendered = []
      progress.preview do
        rendered << :changed
        { "nested/book.rbs" => "class Book\nend\n" }
      end
      assert_empty rendered
      path = Dir.glob(".sigfactory/cache/provisional-*", base: dir).fetch(0)
      assert_includes err.string, File.join(dir, path).dump
      assert_includes err.string, "drafting only"
      assert_match(/\A# Provisional.*\nclass Book\nend\n/, File.read(File.join(dir, path, "nested/book.rbs")))
      refute File.exist?(File.join(dir, "sig"))
    end
  end

  def test_a_failed_preview_never_announces_an_incomplete_directory
    skip unless Process.respond_to?(:fork)

    Dir.mktmpdir do |dir|
      err = StringIO.new
      progress = Sigfactory::RbsProgress.new(err, Sigfactory::Workspace.new(dir), preview: true)
      assert_equal 0, progress.watch {
        progress.preview { { "ok.rbs" => "", "../outside.rbs" => "" } }
        0
      }
      assert_includes err.string, "could not write a preview"
      assert_empty Dir.glob(".sigfactory/cache/*", base: dir)
    end
  end

  def test_a_preview_does_not_accept_a_comparison_ref
    err = StringIO.new
    status = Sigfactory::CLI.new(stderr: err).run(%w[rbs --preview --since HEAD])
    assert_equal 2, status
    assert_includes err.string, "--preview"
  end
end
