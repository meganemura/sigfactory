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
    ["close ||= 3", "close += 3", "close &&= 3"].each { |write| assert_empty found("one.commentable.close.#{write}\n", typed(1, 0, 15)).fetch("close", {}), write }
    assert_empty found("one.commentable[1][2] ||= 3\n", typed(1, 0, 15))
  end

  def test_a_reader_on_a_value_that_may_be_nil_counts_by_what_it_reaches_past_the_nil
    call = typed(1, 0, 15).merge("kind" => "no_method", "method_decls" => nil)

    assert_empty found("one.commentable.title\n", call)
    refute_empty found("one.commentable.title\n", call.merge("past_nil" => { "kind" => "typed", "method_decls" => [READER] }))
  end

  def test_a_delegate_line_of_the_model_calls_the_names_it_hands_on
    handed = ->(text) { Sigfactory::RecordCalls.handed({ "a.rb" => text }, Set[READER, "::Desk::Comment#commentable"]) }
    assert_equal({ "title" => { "a.rb" => [[2, 11]] }, "price" => { "a.rb" => [[2, 19]] } }, handed.("class Comment < Base\n  delegate :title, :price, to: :commentable, allow_nil: true\nend\n"))
    assert_equal({ "title" => { "a.rb" => [[3, 9]] } }, handed.("module Desk\nclass Comment\ndelegate :title, to: :commentable\nend\nend\n"))
    ["class Comment\n  delegate :title, to: :box\nend", "class Comment\n  delegate :title, to: :commentable, prefix: true\nend", "class Comment\n  delegate :title, to: \"commentable.box\"\nend", "class Box\n  delegate :title, to: :commentable\nend",
     "class Comment\n  box.delegate :title, to: :commentable\nend", "class Comment\n  box { delegate :title, to: :commentable }\nend", "class Comment\n  delegate :title, to: :commentable, **given\nend", "class Comment\n  delegate :title\nend",
     "class Comment\n  class Box\n    delegate :title, to: :commentable\n  end\nend", "class Comment\n  class << self\n    delegate :title, to: :commentable\n  end\nend"].each { |text| assert_empty handed.(text), text }
  end

  def test_a_text_that_may_put_another_object_into_an_association_takes_the_list_away
    ["one.association(:commentable).target = box", "one.association(:commentable).target ||= box", "one.association(:commentable).public_send(:target=, box)",
     "one.instance_variable_get(:@association_cache)", "class Box\n  def self.polymorphic_name = 'Box'\nend", "class Box\n  class << self\n    def method_missing(name) = 'Box'\n  end\nend",
     "module Any\n  def method_missing(name) = 'Box'\nend", "one.send(:association_instance_set, :commentable, box)",
     "one.association(:commentable).instance_eval { @target = box }", "module Keeps\n  def keep(box) = @target = box\nend", "one.association(:commentable).instance_eval(\"@target = box\")",
     "one.association(:commentable).send(name, box)", "module ActiveRecord\n  module Associations\n    class Association\n      def keep(box) = @target = box\n    end\n  end\nend",
     "class Framed < SimpleDelegator\n  def class = __getobj__.class\nend", "class Framed < SimpleDelegator\n  delegate :class, to: :__getobj__\nend", "class Framed\n  def_delegators :@box, :id, :class\nend",
     "class Framed\n  %w[id class].each { |name| define_method(name) { @box.send(name) } }\nend", "class Framed\n  alias class kind\nend", "Framed.class_eval <<~CODE\n  def class = Comment\nCODE",
     "class Framed\n  undef_method :class\nend", "class Framed\n  undef class\nend", "class Framed\n  instance_methods.each { |name| undef_method name }\nend",
     "class Proxy < BasicObject\n  def method_missing(name, *) = @box.public_send(name, *)\nend", "Class.new(BasicObject) { def initialize(box) = @box = box }", "class Proxy < make(1)\n  def method_missing(name) = 1\nend",
     "one.commentable = Deck::Proxy.new(box)",
     "one.stub(:commentable, box) { one.commentable.title }", "one.stubs(commentable: box)", "allow(one).to receive(:commentable).and_return(box)", "allow(one).to receive_messages(commentable: box)", "Comment.any_instance.expects(:commentable)",
     "stub_everything(class: Order, title: 'stub')", "stub('box', class: Order)", "double('box', { class: Order })", "stub_everything(**given)", "mock(given)", "double('box', given)", "allow(one).to receive(name)", "stub(key => 1)",
     "OpenStruct.new(class: Order, id: 1)", "box = OpenStruct.new; box[:class] = Order"].each do |text|
      assert Sigfactory::RecordCalls.held_open({ "a.rb" => text }, Set["commentable"], %w[BasicObject Deck::Proxy]), text
    end
    ["class Box\n  def method_missing(name) = super\nend", "class Comment\n  delegate_missing_to :commentable\nend", "target = box", "one.target == box", "link_to 'x', target: '_blank'",
     "class Desk\n  def initialize(box) = @target = box\nend", "node[\"class\"].to_s", "tag.p(\"x\", class: \"price\")", "node.delete(:class)", "one.stubs(:title)", "stub(title: box)", "one.stub(:title, box) { one.title }", "expect(page).to eq(other)", "instance_double(Order, title: box)", "stub_request(:get, address)", "Comment.includes(:commentable)", "undef_method :title", "one.class.name", "Deck.new"].each do |text|
      refute Sigfactory::RecordCalls.held_open({ "a.rb" => text }, Set["commentable"], %w[BasicObject Deck::Proxy]), text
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

  def test_the_templates_command_lists_a_delegate_line
    comment = ->(line) { "class Comment < ApplicationRecord\n  belongs_to :commentable, polymorphic: true\n  #{line}\nend\n" }
    row = listed("app/models/comment.rb" => comment.("delegate :title, to: :commentable")).fetch("within").fetch(0)
    assert_equal [[3, 11]], row.fetch("calls").fetch("title").fetch("app/models/comment.rb")
  end

  def test_a_class_that_is_no_model_but_passes_for_one_takes_the_list_away
    # The boot sees what no text spells in one piece.
    assert_empty listed("app/models/comment_list.rb" => LIST, "config/initializers/box.rb" => "Object.const_set(:Box, Class.new).define_singleton_method([\"polymorphic\", \"name\"].join(\"_\")) { \"Box\" }\n").fetch("within")
  end

  def test_an_object_that_gives_the_class_of_a_record_takes_the_list_away
    framed = "Object.const_set(:Framed, Class.new { define_method([\"cl\", \"ass\"].join) { Comment } })\n"
    frames = "class Framing\n  def frame(comment) = comment.commentable = Framed.new\nend\n"
    assert_empty listed("app/models/comment_list.rb" => LIST, "app/models/framing.rb" => frames, "config/initializers/framed.rb" => framed).fetch("within")
  end

  def test_a_model_with_a_reader_of_its_own_has_none
    own = "class Comment < ApplicationRecord\n  belongs_to :commentable, polymorphic: true\n  def commentable = Struct.new(:title).new(\"a\")\nend\n"
    assert_empty listed("app/models/comment_list.rb" => LIST, "app/models/comment.rb" => own).fetch("within")
  end
end
