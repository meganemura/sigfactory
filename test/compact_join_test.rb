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
    sites = Sigfactory::Workspace.compact_join_exits({ "sample.rb" => source })
    assert_equal Set[["sample.rb", 1, "title"], ["sample.rb", 2, "text"]], sites
    assert_empty Sigfactory::Workspace.compact_join_exits({ "broken.rb" => "def bad = [x].compact_blank.join(" })
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_COMPACT_JOIN"
  end

  def test_replacements_in_other_files_veto_the_result
    direct = { "app/view.rb" => "def title = [name].compact_blank.join" }
    [
      "class Array; def join(*) = 1; end",
      "module Enumerable; def compact_blank = 1; end",
      "using Alternate", "refine Array do; end",
      "alias join other", "alias_method :reject, :other",
      'define_method("jo\x69n") { 1 }', "define_method(name) { 1 }",
      "Array.send(:define_method, :join) { 7 }",
      'Array.__send__("alias_method", :join, :size)',
      "Array.public_send(:send, :define_method, :reject) { 7 }",
      "receiver.public_send(direction, size)",
      'Array.class_eval("def join = 7")',
      "remove_method :join", "undef reject", "def invalid("
    ].each do |code|
      assert_empty Sigfactory::Workspace.compact_join_exits(direct.merge("lib/ext.rb" => code)), code
    end
    assert_equal 1, Sigfactory::Workspace.compact_join_exits(direct.merge("ok.rb" => "# using X\nitems.reject(&:blank?)\nThing.send(:public, :foo)")).size
  end
end
