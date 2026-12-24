# frozen_string_literal: true

# As shop_cases, where a class of the app includes the helper that asks and
# answers with a method of its own.
SHOP = { "write" => {
  "app/controllers/hi_pages_controller.rb" => "class HiPagesController < ActionController::Base\nend\n",
  "app/helpers/hi_words_helper.rb" => "module HiWordsHelper\n  def hi_word = \"a\"\n  def hi_other = \"a\"\nend\n",
  "app/helpers/hi_asking_helper.rb" => "module HiAskingHelper\n  def hi_ask = hi_word\n  def hi_ask_other = hi_other\n  def hi_card = HiCard.new(self).to_s\nend\n",
  "app/models/hi_box.rb" => "class HiBox\n  include HiAskingHelper\n  def hi_word = 1\n  def link_to(*) = 1\nend\n",
  "app/models/hi_card.rb" => "class HiCard\n  attr_reader :context\n  delegate :hi_word, :link_to, to: :context\n  def initialize(context) = @context = context\nend\n"
} }.freeze
CASES = [
  ["HI1 a helper asked by another", nil, "1", "HiAskingHelper#hi_ask"],
  ["HI2 the name that the class does not have", nil, "\"a\"", "HiAskingHelper#hi_ask_other"],
  ["HI3 a delegate to a helper", nil, "1", "HiCard#hi_word"],
  ["HI4 a delegate to Rails' own", nil, "1", "HiCard#link_to"]
].freeze
