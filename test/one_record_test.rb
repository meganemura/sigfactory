# frozen_string_literal: true

require "test_helper"

# Which finds give one record wherever the def goes on, from the text alone.
class OneRecordTest < Minitest::Test
  def test_a_def_that_asks_the_value_goes_on_with_one_record
    assert_equal [["Story", ["id"], []]], asked("story = Story.find(key)\nstory.id\nstory")
    assert_equal [["Story", ["id"], []]], asked("story = Story.preload(:topic).find(key)\nstory.vote = Vote.for(story: story.id)\nstory")
    assert_equal [["Blog::Story", ["title="], []]], asked("story = Blog::Story.find(key)\nstory.title = key\nstory")
    assert_equal [["Story", ["open?"], []]], asked("story = Story.find(key)\nreturn story if key && !story\nstory if story.open?\nstory")
  end

  def test_a_def_that_never_reads_the_local_goes_on_with_any
    assert_equal [["Story", [], []]], asked("story = Story.find(key)\nkey")
  end

  def test_the_test_of_the_write_holds_after_it
    assert_equal [["Story", ["id"], ["Desk@user", "admin?", "params"]]], asked("story ||= Story.find(params[:id]) if @user&.admin?\nif @user && story\n  story.id\nend\nstory")
    assert_equal [["Story", ["id"], ["Desk@user"]]], asked("story ||= Story.where(open: true).find(key) if @user && key\nunless !@user\n  story.id\nend\nstory")
  end

  def test_a_test_that_may_have_changed_holds_nothing
    [
      "story ||= Story.find(key) if @user\nhush\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\n@user = nil\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\nyield\nstory.id if @user\nstory",
      "story ||= Story.find(fresh) if @user\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user && hush\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user.admin?\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user || key\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\n[1].each { hush }\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\nstory.id if @other\nstory",
      "story ||= Story.find(key) if @user\nWiper.new.wipe(self)\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\n@board.clear\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\n\"\#{@board}\"\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\nself.user, key = nil, 1\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\nself.user &&= nil\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\nself[:user] ||= nil\nstory.id if @user\nstory",
      "wipe = -> { @user = nil }\nstory ||= Story.find(key) if @user\nwipe.call\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\n{ key => 1 }\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\n[*key]\nstory.id if @user\nstory",
      "story ||= Story.find(key) if @user\ncase key\nwhen 1 then 2\nend\nstory.id if @user\nstory",
      "story ||= Story.find(params[key.wipe(self)]) if @user\nstory.id if @user\nstory",
      "story ||= Story.where(id: key.wipe(self)).find(key) if @user\nstory.id if @user\nstory"
    ].each { |body| assert_empty asked(body), body }
  end

  def test_a_way_past_the_question_keeps_both
    [
      "story = Story.find(key)\nstory",
      "story = Story.find(key)\nstory.id if key\nstory",
      "story = Story.find(key)\nkey && story.id\nstory",
      "story = Story.find(key)\nkey || story.id\nstory",
      "story = Story.find(key)\nkey&.sub(story.id)\nstory",
      "story = Story.find(key)\nkey.each { story.id }\nstory",
      "story = Story.find(key)\nwhile key\n  story.id\nend\nstory",
      "story = Story.find(key)\nkey ? story.id : nil\nstory",
      "story = Story.find(key)\nif key\n  story.id\nelse\n  key\nend\nstory",
      "story = Story.find(key)\nstory || story.id",
      "story = Story.find(key)\nreturn story if key\nstory.id",
      "story = Story.find(key)\nkeep(story).id\nstory",
      "story = Story.find(key)\n@story = story\nstory.id\nstory",
      "story = Story.find(key)\nstory.vote = story\nstory",
      "story = Story.find(key)\nstory.sort_by(&story)\nstory",
      "story = Story.find(key)\nputs \"\#{story}\", story.id\nstory",
      "story = Story.find(key)\nkeep(story:).id\nstory",
      "story = Story.find(key)\nstory&.id if key\nstory"
    ].each { |body| assert_empty asked(body), body }
  end

  def test_each_way_that_asks_leaves_none
    assert_equal [["Story", %w[id name], []]], asked("story = Story.find(key)\nif key\n  story.id\nelse\n  story.name\nend\nstory")
    assert_equal [["Story", ["id"], []]], asked("story = Story.find(key)\nif key\n  return 1\nelse\n  story.id\nend\nstory")
  end

  def test_a_def_that_goes_on_after_a_raise_has_none
    [
      "story = Story.find(key)\nstory.id rescue nil\nstory",
      "story = Story.find(key)\nbegin\n  story.id\nrescue NoMethodError\n  nil\nend\nstory",
      "story = Story.find(key)\nstory.id\nstory\nrescue NoMethodError\n  story",
      "story = Story.find(key)\nstory.id\nstory\nensure\n  @story = story",
      "story = nil\n@later = proc { story }\nstory = Story.find(key)\nstory.id\nstory",
      "story = Story.find(key)\n@held = binding\nstory.id\nstory"
    ].each { |body| assert_empty asked(body), body }
  end

  def test_another_find_or_another_key_has_none
    [
      "story = stories.find(key)\nstory.id\nstory",
      "story = Story.newest.find(key)\nstory.id\nstory",
      "story = Story.find(*key)\nstory.id\nstory",
      "story = Story.find(key, 2)\nstory.id\nstory",
      "story = Story.find(id: key)\nstory.id\nstory",
      "story = Story.find(key) { true }\nstory.id\nstory",
      "story = Story.find(&key)\nstory.id\nstory",
      "story = Story.find key\nstory.id\nstory",
      "story = Story.find(\"a\#{key}\")\nstory.id\nstory",
      "story = Story.find(id = key)\nstory.id\nid",
      "story = Story.find((id, _ = key))\nstory.id\nid",
      "story = Story.find(key => id)\nstory.id\nstory",
      "story = Story&.find(key)\nstory.id\nstory",
      "@story = Story.find(key)\n@story.id\n@story",
      "story = Story.find(key)"
    ].each { |body| assert_empty asked(body), body }
  end

  def test_the_rounds_read_a_string_of_the_same_length
    text = "def one(key)\n  story ||= Story.find(params[:id]) if key\n  story.id\n  story\nend\n"
    found = Sigfactory::OneRecord.of(text).to_set(&:asked)
    written = Sigfactory::OneRecord.written(text, found)
    assert_equal text.sub("(params[:id])", "\"params[:id]\""), written
    assert_equal text, Sigfactory::OneRecord.written(text, Set.new)
    assert_equal "Story.find(params[:id])", Sigfactory::OneRecord.unwritten("Story.find\"params[:id]\"")
    assert Prism.parse(written).success?
  end

  private

  def asked(body) = Sigfactory::OneRecord.of("class Desk\ndef one(key)\n#{body}\nend\nend\n").map(&:asked)
end
