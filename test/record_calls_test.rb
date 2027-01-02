# frozen_string_literal: true

require "test_helper"
require "json"

# The calls that stand on what a polymorphic belongs_to gives, as the
# templates command lists them for a rename tool, and where the list has to
# stay empty.
class RecordCallsTest < Minitest::Test
  READER = "::Comment#commentable"

  def typed(line, from, to, decls = [READER]) = { "start" => { "line" => line, "column" => from }, "end" => { "line" => line, "column" => to }, "kind" => "typed", "method_decls" => decls }

  def found(text, *calls) = Sigfactory::RecordCalls.found([{ "path" => "a.rb", "calls" => calls }], Set[READER], { "a.rb" => text })

  def test_a_call_counts_where_it_stands_on_the_reader_itself
    assert_equal({ "title" => { "a.rb" => [[1, 0]] } }, found("one.commentable.title\n", typed(1, 0, 15)))
    assert_equal({ "title" => { "a.rb" => [[1, 4]] } }, found("é = one.commentable&.title\n", typed(1, 4, 19)))
    assert_empty found("one.commentable\ntitle\n", typed(1, 0, 15))
    assert_empty found("keep(one.commentable).title\n", typed(1, 5, 20))
    assert_empty found("one.commentable.title\n", typed(1, 0, 15, [READER, "::Box#commentable"]))
  end

  def test_two_calls_of_a_name_at_one_place_both_have_to_stand_on_it
    assert_equal({ "a.rb" => [[2, 0]] }, found("one.commentable.close.close\none.commentable.close\n", typed(1, 0, 15), typed(2, 0, 15)).fetch("close"))
  end

  def test_a_reader_on_a_value_that_may_be_nil_counts_by_what_it_reaches_past_the_nil
    call = typed(1, 0, 15).merge("kind" => "no_method", "method_decls" => nil)

    assert_empty found("one.commentable.title\n", call)
    refute_empty found("one.commentable.title\n", call.merge("past_nil" => { "kind" => "typed", "method_decls" => [READER] }))
  end

  def test_a_text_that_may_put_another_object_into_an_association_takes_the_list_away
    ["one.association(:commentable).target = box", "one.association(:commentable).target ||= box", "one.association(:commentable).public_send(:target=, box)",
     "one.instance_variable_get(:@association_cache)", "class Box\n  def self.polymorphic_name = 'Box'\nend", "class Box\n  class << self\n    def method_missing(name) = 'Box'\n  end\nend",
     "module Any\n  def method_missing(name) = 'Box'\nend", "one.send(:association_instance_set, :commentable, box)"].each do |text|
      assert Sigfactory::RecordCalls.held_open({ "a.rb" => text }), text
    end
    ["class Box\n  def method_missing(name) = super\nend", "class Comment\n  delegate_missing_to :commentable\nend", "target = box", "one.target == box", "link_to 'x', target: '_blank'"].each do |text|
      refute Sigfactory::RecordCalls.held_open({ "a.rb" => text }), text
    end
  end

  LIST = <<~RUBY
    class CommentList
      def first_line(comment) = Comment.first!.commentable.title
      def second(comment) = Comment.first!.commentable&.close
      def third(comment) = comment.title
    end
  RUBY

  def listed(files)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      files.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "templates", "tmp/compiled")
      assert_equal [0, ""], [status, err]
      JSON.parse(File.read(File.join(dir, "tmp/compiled/templates.json"))).fetch("apart")
    end
  end

  def test_the_templates_command_lists_them_with_the_files_it_read
    apart = listed("app/models/comment_list.rb" => LIST)

    row = apart.fetch("within").fetch(0)
    assert_equal [["::ActiveRecord::Base"], Sigfactory::RecordCalls::PREMISE], row.values_at("classes", "assumes")
    assert_equal({ "title" => { "app/models/comment_list.rb" => [[2, 28]] }, "close" => { "app/models/comment_list.rb" => [[3, 24]] } },
                 row.fetch("calls").transform_values { _1.slice("app/models/comment_list.rb") }.reject { _2.empty? })
  end

  def test_a_class_that_is_no_model_but_passes_for_one_takes_the_list_away
    # The boot sees what no text spells in one piece.
    assert_empty listed("app/models/comment_list.rb" => LIST, "config/initializers/box.rb" => "Object.const_set(:Box, Class.new).define_singleton_method([\"polymorphic\", \"name\"].join(\"_\")) { \"Box\" }\n").fetch("within")
  end

  def test_a_model_with_a_reader_of_its_own_has_none
    own = "class Comment < ApplicationRecord\n  belongs_to :commentable, polymorphic: true\n  def commentable = Struct.new(:title).new(\"a\")\nend\n"
    assert_empty listed("app/models/comment_list.rb" => LIST, "app/models/comment.rb" => own).fetch("within")
  end
end
