# frozen_string_literal: true

require_relative "../../test/test_helper"
require "hegel"
require_relative "selection"

class RegistryShapeTest < Minitest::Test
  include Hegel::Syntax::Methods
  include VerifiedGeneration

  def test_missing_record_overload_keeps_the_result_but_fails_the_shape
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    key = "Comment#update"
    altered = files.transform_values do |text|
      next text unless text.match?(/^class ::Comment\b/)

      text.sub(/^(  def update: [^\n]+\n) +\| \(\{ [^\n]+\n/) { $1 }
    end
    before = definitions(files, [key]).fetch(key).fetch(0)
    assert_equal ENV["SIGFACTORY_PERMITTED_PARAMS"] == "0" ? 3 : 4, before.size
    assert_equal [before.first, *before.drop(2)], definitions(altered, [key]).fetch(key).fetch(0)
    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
    refute_includes error.message, "RegistryResults.checkOn"
  end

  def test_parameters_overload_is_required_exactly_when_enabled
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    key = "Comment#update"
    arm = "(::ActionController::Parameters attributes) -> bool?"
    files = writer.files
    before = definitions(files, [key]).fetch(key).fetch(0)
    enabled = ENV["SIGFACTORY_PERMITTED_PARAMS"] != "0"
    assert_equal enabled, before.include?(arm)
    altered = files.transform_values do |text|
      next text unless text.match?(/^class ::Comment\b/)

      text.sub(/^  def update: .*?\n(?: +\| .*?\n)*/) do |definition|
        enabled ? definition.lines.reject { _1.include?(arm) }.join : definition + "    | #{arm}\n"
      end
    end
    after = definitions(altered, [key]).fetch(key).fetch(0)
    assert_equal enabled ? before.take(3) : before + [arm], after
    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
    refute_includes error.message, "RegistryResults.checkOn"
  end

  def test_routed_column_values_reject_a_narrower_touch_keyword
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    key = "Order::_Record#update_columns"
    files = writer.files
    altered = files.transform_values do |text|
      next text unless text.match?(/^interface ::Order::_Record$/)

      text.sub(/^(  def update_columns: [^\n]*\?touch: )untyped/) { "#{$1}bool" }
    end
    before = definitions(files, [key]).fetch(key).fetch(0)
    after = definitions(altered, [key]).fetch(key).fetch(0)
    assert_equal 3, before.size
    refute_equal before.first, after.first
    assert_equal [before.first.sub("?touch: untyped", "?touch: bool"), *before.drop(1)], after
    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
    refute_includes error.message, "RegistryResults.checkOn"
    refute_includes error.message, "RecordEmission.checkOn"
  end

  # The app may define the writer of a column itself, and it then takes what
  # that method takes, so the keyword of an assignment stays open.
  def test_a_writer_of_another_method_leaves_its_keyword_open
    key = "Comment#update"
    typed = definitions(Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped).files, [key]).fetch(key).fetch(0)
    name = typed.first[/\?(\w+): ::String/, 1]
    models = Shop.facts.models.map { |model| model.name == "Comment" ? model.with(replaced: { "#{name}=" => "app/models/comment.rb" }) : model }
    writer = Observed.new(Shop.facts.with(models:), Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    open = definitions(files, [key]).fetch(key).fetch(0)
    assert_includes open.first, "?#{name}: untyped"
    assert_includes compare(writer).fetch(:verified), key

    altered = files.transform_values do |text|
      text.match?(/^class ::Comment\b/) ? text.sub(/^(  def update: [^\n]*\?#{name}: )untyped/) { "#{$1}::String" } : text
    end
    assert_includes definitions(altered, [key]).fetch(key).fetch(0).first, "?#{name}: ::String"
    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
  end

  def test_a_method_between_the_attributes_and_their_writers_leaves_the_shape_unclaimed
    key = "Comment#update"
    models = Shop.facts.models.map { |model| model.name == "Comment" ? model.with(takers: { "assign_attributes" => "app/models/comment.rb" }) : model }
    report = compare(Observed.new(Shop.facts.with(models:), Shop.declarations, Shop.outlines, C.shipped))
    refute_includes report.fetch(:verified), key
    assert_includes report.fetch(:registry), key
  end

  def test_shop_rejects_changed_registry_shape
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    key = "Comment#decrement"
    before = definitions(files, [key]).fetch(key).fetch(0)
    altered = files.transform_values do |text|
      next text unless text.include?("class ::Comment\n") || text.include?("class ::Comment ")

      text.sub(/(  def decrement: .*?)\?untyped by/, "\\1untyped by")
    end
    after = definitions(altered, [key]).fetch(key).fetch(0)
    assert_equal [before.fetch(0).sub("?untyped by", "untyped by")], after
    refute_equal before, after

    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
  end
end
