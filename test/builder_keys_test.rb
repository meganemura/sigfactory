# frozen_string_literal: true

require "test_helper"

class BuilderKeysTest < Minitest::Test
  def keys(text) = Sigfactory::BuilderKeys.of(text)

  def test_each_name_called_on_json_is_a_key
    assert_equal %w[book title users], keys("json.title book.title\njson.users(users) { |user| json.book user.name }")
  end

  def test_the_parameter_of_a_block_with_no_list_is_a_builder
    assert_equal %w[author name], keys("json.author { |author| author.name \"Ada\" }")
    assert_equal %w[authors], keys("json.authors(list) { |author| author.name }")
    assert_equal %w[name total], keys("Jbuilder.new { |page| page.total 1 }\nJbuilder.encode do |page|\n  page.name 2\nend")
  end

  def test_what_jbuilder_or_ruby_defines_is_no_key
    assert_empty keys("json.array!(list) { |one| one }\njson.(book, :title)\njson._scope\njson.instance_eval { 1 }\njson.title = 1")
  end

  # The keys of the templates and of the checked files are in the facts of a
  # run alone, so a changed template boots nothing.
  def test_a_run_reads_the_keys_of_templates_and_of_checked_files
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "app/models"))
      File.write(File.join(dir, "app/models/page.rb"), "class Page\n  def to_json = Jbuilder.encode { |json| json.heading 1 }\nend\n")
      template = Sigfactory::Facts::Template.new(default_render: [], path: "app/views/pages/show.json.jbuilder", handler: "jbuilder", format: "json", owner: nil, owners: [], rendered_by: nil, locals: nil,
                                                  undeclared_locals: nil, streamed: nil, unrendered: nil, code: "json||=JbuilderTemplate.new(self); json.title 1", unread: nil)
      facts = Shop.facts.with(templates: [template])
      read = Sigfactory::Workspace.new(dir).with_checked(facts, ["app/models/page.rb"], Shop.declarations)
      assert_equal %w[heading title], read.expansions.to_h.fetch("builder_keys").map { _1.fetch("accessor") }
      assert_nil facts.expansions.to_h["builder_keys"]
    end
  end

  # A key that no text spells where BuilderKeys looks works all the same.
  def test_no_key_of_a_builder_is_refused
    refused = ->(type) { Sigfactory::Diagnostic.new(path: "app/views/pages/show.json.jbuilder", line: 1, column: 0, severity: "error", id: "Ruby::NoMethod", message: "Type `#{type}` does not have method `title`",
                                                       model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil) }
    classes = Sigfactory::AnsweringClasses.new(Shop.facts, ->(_) { "" }, declared: -> { Set[] }) { [] }
    assert classes.answers?(refused.("::JbuilderTemplate"))
    assert classes.answers?(refused.("::Jbuilder"))
    refute classes.answers?(refused.("::Order"))
  end

  def test_a_render_that_hands_a_template_another_json_is_found
    handed = ->(text) { Sigfactory::BuilderKeys.other_builder(text) }
    assert_equal 1, handed.('render partial: "line", locals: { json: Other.new }')
    assert_equal 2, handed.("json = Other.new\nrender \"line\", json:")
    assert_equal 1, handed.('json.partial! "line", "json" => other')
    assert_nil handed.("render json: book, status: :created")
    assert_nil handed.("json.lines(rows) { |row| json.partial! \"line\", json: json, row: row }")
    assert_nil handed.("post books_url, json: { title: 1 }")
    assert_equal 1, handed.("locals = defaults.merge(json: other)")
    assert_equal 1, handed.("locals[:json] = other")
    assert_equal 1, handed.("locals[:json] ||= other")
    assert_equal 1, handed.('render partial: "line", object: other, as: :json')
    assert_equal 1, handed.('json.partial! "line", collection: others, as: "json"')
    assert_equal 1, handed.('def line(json) = render("line", json: json)')
    assert_equal 1, handed.('other.tap { |json| render "line", json: json }')
    assert_equal 1, handed.('other.tap { |json| render "line", json: }')
    assert_nil handed.('Jbuilder.new { |json| render "line", json: json }')
    assert_nil handed.('json||=JbuilderTemplate.new(self); json.partial! "line", json: json')
    assert_nil handed.("post books_url, params: { title: 1 }, as: :json")
    assert_nil handed.("params[:json]\nrespond_to { |format| format.json { render json: book } }")
  end

  def test_a_use_of_jbuilder_that_may_make_a_builder_of_another_class_is_found
    other = ->(text) { Sigfactory::BuilderKeys.other_builder(text) }
    assert_equal 1, other.("class LoudJson < Jbuilder\nend")
    assert_equal 1, other.("Class.new(JbuilderTemplate) { def title = 1 }")
    assert_equal 2, other.("base =\n  ::Jbuilder")
    assert_equal 1, other.('"JbuilderTemplate".constantize')
    assert_equal 1, other.("JbuilderTemplate.prepend(Loud)")
    assert_equal 1, other.("class Jbuilder\n  def loud = 1\nend")
    assert_equal 1, other.("JbuilderTemplate.define_method(:method_missing) { |key, *| set!(key, 1) }")
    assert_nil other.("Jbuilder.key_format camelize: :lower\nJbuilder.new { |json| json.title 1 }\njson||=JbuilderTemplate.new(self)")
  end

  def test_a_text_with_no_builder_or_that_does_not_parse_has_none
    assert_empty keys("book.title")
    assert_empty keys("json.title(")
  end
end
