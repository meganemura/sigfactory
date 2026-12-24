# frozen_string_literal: true

# A helper calls another helper of the same views on self, and an object that
# was handed the view calls it there, itself or through `delegate`. Every
# method that may stand on such a view answers: another helper of the name, one
# that helper_method writes, one of a class that includes the caller, and one
# that code gives a single view or puts in place later.
# [name, nil, run-time value, target]
HELPER = ->(name, body) { "module #{name}\n#{body}\nend\n" }
SHOP = { "write" => {
  "app/controllers/ha_pages_controller.rb" => "class HaPagesController < ActionController::Base\n  helper_method :ha_given, :ha_both\n  def ha_given = 1\n  def ha_both = 1\nend\n",
  "app/helpers/ha_words_helper.rb" => HELPER.("HaWordsHelper", <<~RUBY),
    def ha_plain = "a"
    def ha_twice = "a"
    def ha_both = "a"
    def ha_boxed = "a"
    def ha_single = "a"
    def ha_extended = "a"
    def ha_late = "a"
    def ha_ahead = "a"
    def ha_kept(value) = value
    def ha_own = self
    def ha_carded = "a"
    def ha_handed = "a"
    def ha_nil = nil
    def ha_tested = "a"
  RUBY
  "app/helpers/ha_other_helper.rb" => HELPER.("HaOtherHelper", "  def ha_twice = 1"),
  "app/helpers/ha_asking_helper.rb" => HELPER.("HaAskingHelper", <<~RUBY),
    def ha_ask_plain = ha_plain
    def ha_ask_twice = ha_twice
    def ha_ask_both = ha_both
    def ha_ask_given = ha_given
    def ha_ask_boxed = ha_boxed
    def ha_ask_single = ha_single
    def ha_ask_extended = ha_extended
    def ha_ask_late = ha_late
    def ha_ask_ahead = ha_ahead
    def ha_ask_kept = ha_kept(1)
    def ha_ask_own = ha_own
    def ha_ask_nil = ha_nil
    def ha_ask_tested = ha_tested
    def ha_card = HaCard.new(self).box
  RUBY
  "app/models/ha_box.rb" => "class HaBox\n  include HaAskingHelper\n  def ha_boxed = 1\nend\n",
  "app/models/ha_single.rb" => "class HaSingle\n  def self.run(view) = view.define_singleton_method(:ha_single) { 1 }\nend\n",
  "app/models/ha_extended.rb" => "module HaExtended\n  def ha_extended = 1\nend\nclass HaExtending\n  def self.run(view) = view.extend(HaExtended)\nend\n",
  "app/models/ha_card.rb" => <<~RUBY,
    class HaCard
      attr_reader :context
      delegate :ha_carded, :tag, :link_to, :content_tag, :orders_path, :truncate, to: :context
      delegate :ha_handed, :image_tag, to: :@context
      def initialize(context) = @context = context
      def box = tag.div("x")
      def named = tag("br")
      def link = link_to("x", "/")
      def word = context.ha_carded
    end
  RUBY
  "config/initializers/ha_words.rb" => <<~RUBY,
    module HaFront
      def ha_ahead = 1
    end
    Rails.application.config.to_prepare do
      HaWordsHelper.class_eval { def ha_late = 1 }
      HaWordsHelper.prepend HaFront
    end
  RUBY
  "test/ha_asking_helper_test.rb" => "require \"test_helper\"\nclass HaAskingHelperTest < ActionView::TestCase\n  def ha_tested = 1\n  test(\"x\") { assert_equal 1, ha_ask_tested }\nend\n"
} }.freeze
CASES = [
  ["HA1 another helper", nil, "\"a\"", "HaAskingHelper#ha_ask_plain"],
  ["HA2 two helpers of the name", nil, "1", "HaAskingHelper#ha_ask_twice"],
  ["HA2b the other one", nil, "\"a\"", "HaAskingHelper#ha_ask_twice"],
  ["HA3 a helper and helper_method", nil, "1", "HaAskingHelper#ha_ask_both"],
  ["HA4 helper_method alone", nil, "1", "HaAskingHelper#ha_ask_given"],
  ["HA5 a class that includes the caller", nil, "1", "HaAskingHelper#ha_ask_boxed"],
  ["HA6 a method of one view", nil, "1", "HaAskingHelper#ha_ask_single"],
  ["HA7 a view that code extends", nil, "1", "HaAskingHelper#ha_ask_extended"],
  ["HA8 a body put in place later", nil, "1", "HaAskingHelper#ha_ask_late"],
  ["HA9 a prepended module", nil, "1", "HaAskingHelper#ha_ask_ahead"],
  ["HA10 a helper that gives its argument back", nil, "1", "HaAskingHelper#ha_ask_kept"],
  ["HA11 a helper that gives self", nil, "HaPagesController.new.view_context", "HaAskingHelper#ha_ask_own"],
  ["HA12 nil", nil, "nil", "HaAskingHelper#ha_ask_nil"],
  ["HA13 a test that Rails mixes the helper into", nil, "1", "HaAskingHelper#ha_ask_tested"],
  ["HA14 a delegate to a helper", nil, "\"a\"", "HaCard#ha_carded"],
  ["HA15 a delegate to the view's variable", nil, "\"a\"", "HaCard#ha_handed"],
  ["HA16 a delegated tag with no argument", nil, "HaPagesController.new.view_context.tag", "HaCard#tag"],
  ["HA17 an element of a delegated tag", nil, "HaPagesController.new.view_context.tag.div(\"x\")", "HaCard#box"],
  ["HA18 a delegated tag with a name", nil, "HaPagesController.new.view_context.tag(\"br\")", "HaCard#named"],
  ["HA19 a delegated link_to", nil, "HaPagesController.new.view_context.link_to(\"x\", \"/\")", "HaCard#link_to"],
  ["HA20 a delegated route", nil, "\"/orders\"", "HaCard#orders_path"],
  ["HA21 a delegated truncate, which gives nil for nil", nil, "nil", "HaCard#truncate"],
  ["HA22 a helper asked on the view", nil, "\"a\"", "HaCard#word"]
].freeze
