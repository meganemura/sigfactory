# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/asked_callbacks"
require "sigfactory/refusals/literal_shapes"

# What the condition of a model's callback says of the method it runs.
class AskedCallbacksTest < Minitest::Test
  PARCEL = <<~RUBY
    class Parcel < ApplicationRecord
      before_save :tidy, if: :note?

      private

      def tidy
        self.note = note.squish
      end
    end
  RUBY

  def written(text = PARCEL, others: [], defined: [])
    asked = Sigfactory::AskedCallbacks.new([text, *others], Set["note", "sent_at", "gift", "coupon"], Set["note", "sent_at", "gift"]) { defined.include?(_1) }
    Sigfactory::LiteralShapes.new(text, [], Sigfactory::FilteredReaders::NO_QUERIES, Set.new, asked.edits(Prism.parse(text).value)).written
  end

  def head(callback, body = "self.note = note.squish", **)
    text = PARCEL.sub("before_save :tidy, if: :note?", callback).sub("self.note = note.squish", body)
    written(text, **)&.lines&.find { _1.include?(".compact.fetch(0)") }&.strip
  end

  def test_a_read_in_the_method_holds_a_value
    assert_includes written, "    self.note = [note].compact.fetch(0).squish\n"
    short = PARCEL.sub(/  def tidy.*?  end\n/m, "  def tidy = self.note = self.note.squish\n")
    assert_includes written(short), "  def tidy = self.note = [self.note].compact.fetch(0).squish\n"
  end

  def test_the_conditions_that_show_a_value
    note = "self.note = [note].compact.fetch(0).squish"
    ["after_commit :tidy, on: :create, if: :note?", "validate :tidy, if: :note", "before_save :tidy, if: -> { note? }", "before_save :tidy, if: -> { note.present? }", "before_save :tidy, if: ->(one) { one.note.present? }", "before_save :tidy, if: -> { note? && status_changed? }",
     "before_save :tidy, if: -> { !archived? && self.note }"].each { |line| assert_equal note, head(line), line }
    assert_equal "log([note].compact.fetch(0), [sent_at].compact.fetch(0))", head("before_save :tidy, if: -> { note? && sent_at? }", "log(note, sent_at)")
    assert_equal "log([coupon].compact.fetch(0).code)", head("after_save :tidy, if: :coupon", "log(coupon.code)")
    assert_equal note, head("before_save :tidy, if: -> { note? && sent_at? }\n  after_create :tidy, if: :note?")
  end

  # A read behind a call that may change the column is left as it is.
  def test_the_reads_up_to_a_change
    sure = "[note].compact.fetch(0)"
    { "self.note = nil; note.size" => nil, "reload; note.size" => nil, "note.size; reload; note.size" => "#{sure}.size; reload; note.size", "Forget.call(self); note.size" => nil, "self.note, a = nil; note.size" => nil,
      "self.note = note.strip; note.size" => "self.note = #{sure}.strip; #{sure}.size", "self.note = note.presence; note.size" => "self.note = #{sure}.presence; note.size", "self.gift = 1; note.size" => "self.gift = 1; #{sure}.size",
      "note.lines.each { |one| note.size; reload }" => "#{sure}.lines.each { |one| note.size; reload }", "errors.add(:note, note.size); note.size" => "errors.add(:note, #{sure}.size); #{sure}.size",
      "log(note.size) if reload" => nil, "log(note.size) unless clean_note" => nil, "note.size if self.gift = 1" => "#{sure}.size if self.gift = 1", "with_lock { note.size }" => nil,
      "Later.run { note.size }" => "Later.run { #{sure}.size }", "Later.run { note.size }; self.note = nil" => nil,
      "log(note:); later { note.size }" => nil, "-> { note.size }.call" => nil, "Rails.logger.info(note.size)" => "Rails.logger.info(#{sure}.size)" }.each do |body, expected|
      expected.nil? ? assert_nil(head("before_save :tidy, if: :note?", body), body) : assert_equal(expected, head("before_save :tidy, if: :note?", body), body)
    end
    assert_equal "self.note = #{sure}.strip; note.size", head("before_save :tidy, if: :note?", "self.note = note.strip; note.size", others: ["normalizes :note, with: ->(one) { one.presence }"])
    assert_nil head("before_save :tidy, if: :coupon", "self.coupon_id = nil; coupon.code")
  end

  def test_the_conditions_that_show_none
    ["before_save :tidy", "before_save :tidy, unless: :note?", "before_save :tidy, if: :urgent?", "before_save :tidy, if: -> { note? || gift? }", "before_save :tidy, if: %i[note? clear]", "before_save :tidy, if: :note?, unless: :clear", "before_save :tidy, if: -> { note? && clear }",
     "before_save :tidy, if: -> { note? && other.clear? }", "before_save :tidy, if: -> { other.note? }", "before_save :tidy, if: -> { note.nil? }", "before_save :tidy, if: -> { !note }", "before_save :tidy, if: :coupon?", "before_save :tidy, **options", "before_save :tidy, if: :note?, **more"].each { |line| assert_nil head(line), line }
    assert_nil head("before_save :tidy, if: :note?", defined: ["note?"])
    assert_nil head("before_save :tidy, if: :note?", defined: ["note"])
    assert_nil head("before_save :tidy, if: -> { note? && status_changed? }", defined: ["status_changed?"])
  end

  def test_a_method_that_something_else_runs_too
    ["before_save :tidy, if: :note?\n  after_create :tidy", "before_save :tidy, if: :note?\n  set_callback :save, :before, :tidy", "before_save :tidy, if: :note?\n  def retidy = tidy", "before_save :tidy, if: :note?\n  alias_method :clean, :tidy", "before_save :tidy, if: :note?\n  with_options(on: :update) { |one| one.validate :tidy }"].each { |line| assert_nil head(line), line }
    assert_nil written(others: ["Parcel.new.send(\"tidy\")"])
    assert_nil written(others: ["class Crate < Parcel\n  def tidy\n    self.note = nil\n    super\n  end\nend"])
    assert written(others: ["class Crate\n  before_save :tidy, if: :note?\n  def tidy = nil\nend"])
  end
end
