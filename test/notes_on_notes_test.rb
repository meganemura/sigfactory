# frozen_string_literal: true

require "test_helper"

# A write whose value is there only because an earlier test in the def shows
# that another variable holds one (CLI#held_lines).
class NotesOnNotesTest < Minitest::Test
  BADGES = <<~'RUBY'
    class Badges
      def name_it(line) = @name = "#{line}".split(",").first

      def clear
        @long = nil
        @wide = nil
      end

      def show
        return unless @name

        @long = @name.size
        @long + 1
      end

      def further
        return unless @name

        @long = @name.size
        @wide = @long.succ
        @wide + 2
      end

      def unasked = @long + 3
    end
  RUBY

  def test_a_write_under_a_note_holds_a_value
    Dir.mktmpdir do |root|
      { "badges.gemspec" => 'Gem::Specification.new { |s| s.name = "badges" }', "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n", "lib/badges.rb" => BADGES }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check")
      found = out.scan(/^lib\/badges\.rb:(\d+)/).flatten.map { BADGES.lines[_1.to_i - 1].strip }
      assert_equal ["def unasked = @long + 3"], found, out + err
    end
  end
end
