# frozen_string_literal: true

# As shop_cases, where a module is put ahead of the helper that answers.
SHOP = { "write" => {
  "app/controllers/hp_pages_controller.rb" => "class HpPagesController < ActionController::Base\nend\n",
  "app/helpers/hp_words_helper.rb" => "module HpWordsHelper\n  def hp_word = \"a\"\nend\n",
  "app/helpers/hp_asking_helper.rb" => "module HpAskingHelper\n  def hp_ask = hp_word\n  def hp_card = HpCard.new(self).to_s\nend\n",
  "app/models/hp_card.rb" => "class HpCard\n  attr_reader :context\n  delegate :hp_word, to: :context\n  def initialize(context) = @context = context\nend\n",
  "config/initializers/hp_words.rb" => <<~RUBY
    module HpFront
      def hp_word = 1
    end
    Rails.application.config.to_prepare { HpWordsHelper.prepend HpFront }
  RUBY
} }.freeze
CASES = [
  ["HP1 a helper asked by another", nil, "1", "HpAskingHelper#hp_ask"],
  ["HP2 a delegate to a helper", nil, "1", "HpCard#hp_word"]
].freeze
