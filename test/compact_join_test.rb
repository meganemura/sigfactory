# frozen_string_literal: true

require_relative "test_helper"

class CompactJoinTest < Minitest::Test
  def test_only_a_direct_literal_join_can_use_the_boot_observation
    source = <<~'SOURCE'
      def title = [name, bio].compact_blank.join(" - ")
      def text = [value].compact_blank.join
      def subclass(x) = x.compact_blank.join
      def other = Custom.new.compact_blank.join
      def block = [x].compact_blank { break 1 }.join
      def early = [(return 1 if x)].compact_blank.join
      def forwarded(&) = [x].compact_blank.join(&)
      def nullable = [x].compact_blank&.join
      def ambiguous = [x].compact_blank.join; def another = nil
      def self.singleton = [x].compact_blank.join
      def separator = [x].compact_blank.join(other)
      def rescued = [x].compact_blank.join rescue nil
    SOURCE
    sites = Sigfactory::Workspace.compact_join_exits("sample.rb" => source)
    assert_equal Set[["sample.rb", 1, "title"], ["sample.rb", 2, "text"]], sites
    assert_empty Sigfactory::Workspace.compact_join_exits("broken.rb" => "def bad = [x].compact_blank.join(")
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_COMPACT_JOIN"
  end
end
