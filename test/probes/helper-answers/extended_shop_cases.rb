# frozen_string_literal: true

# As shop_cases, where code gives a module to one view.
SHOP = { "write" => {
  "app/controllers/he_pages_controller.rb" => "class HePagesController < ActionController::Base\nend\n",
  "app/helpers/he_words_helper.rb" => "module HeWordsHelper\n  def he_word = \"a\"\nend\n",
  "app/helpers/he_asking_helper.rb" => "module HeAskingHelper\n  def he_ask = he_word\n  def he_card = HeCard.new(self).to_s\nend\n",
  "app/models/he_shown.rb" => "module HeShown\n  def button_to(*) = 1\n  def he_word = 1\nend\nclass HeShowing\n  def self.run(view) = view.extend(HeShown)\nend\n",
  "app/models/he_card.rb" => "class HeCard\n  attr_reader :context\n  delegate :button_to, :he_word, to: :context\n  def initialize(context) = @context = context\nend\n"
} }.freeze
CASES = [
  ["HE1 a helper asked by another", nil, "1", "HeAskingHelper#he_ask"],
  ["HE2 a delegate to Rails' own", nil, "1", "HeCard#button_to"],
  ["HE3 a delegate to a helper", nil, "1", "HeCard#he_word"]
].freeze
