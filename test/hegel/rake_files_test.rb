# frozen_string_literal: true

require "test_helper"
require "sigfactory/checker/rake_files"
require "hegel"

# The text the checker reads for a Rake file is the file as it stands and
# one line after the last, so every line and every column stays where it
# was. A text the line cannot follow is read as it is, with the reason.
class RakeFilesPropertyTest < Minitest::Test
  include Hegel::Syntax::Methods

  SETTINGS = { test_cases: 100, seed: 11 }.freeze

  STATEMENTS = [
    "namespace :orders do", "end", "desc \"Tidy\"", "task tidy: :environment do |t, args|", "Order.where(status: 1)",
    "def ready? = true", "def self.later; end", "x = [1, 2].map { _1 + 1 }", "return unless ready?", "puts <<~TEXT\n  done\nTEXT", "# a note", "", "LIMIT = 3", "class Helper; end"
  ].freeze

  def test_the_file_stays_as_it_is_in_front_of_the_note
    Hegel.test(**SETTINGS) do |tc|
      # Balanced blocks: each opener drawn is closed at the end.
      body = Array.new(tc.draw(integers(min_value: 0, max_value: 8))) { tc.draw(sampled_from(STATEMENTS - ["end"])) }
      opened = body.count { _1.end_with?(" do", " do |t, args|") }
      ended = tc.draw(booleans) ? "\n" : ""
      text = [*body, *Array.new(opened, "end")].join("\n") + ended
      read, reason = Sigfactory::RakeFiles.wrap(text)
      assert_nil reason
      result = Prism.parse(read.to_s)
      assert result.success?, read
      assert read.to_s.start_with?(text), read
      assert_equal "# @type self: ::#{Sigfactory::RakeFiles::MAIN}", result.comments.last.slice
      assert_equal text.lines.size + 1, read.to_s.lines.size
    end
  end

  def test_a_text_the_note_cannot_follow_is_read_as_it_is
    {
      "task :a\n__END__\ndata\n" => "it has data after __END__",
      "task :a do\n" => "it does not parse"
    }.each do |text, reason|
      assert_equal [nil, reason], Sigfactory::RakeFiles.wrap(text), text
    end
  end

  def test_the_signature_includes_what_main_is_extended_with
    assert_equal "module Sigfactory\n  class RakeMain\n    include ::Rake::DSL\n  end\nend\n",
                 Sigfactory::RakeFiles.signature(["Rake::DSL"])
    assert Sigfactory::RakeFiles.file?("lib/tasks/orders.rake")
    assert Sigfactory::RakeFiles.file?("Rakefile")
    refute Sigfactory::RakeFiles.file?("lib/tasks/orders.rb")
  end
end
