# frozen_string_literal: true

# As shop_cases, where the app puts another body in place of a view's method
# from Rails: a helper of the name, a module that code gives one view, and a
# class that includes the module.
SHOP = { "write" => {
  "app/controllers/hr_pages_controller.rb" => "class HrPagesController < ActionController::Base\nend\n",
  "app/helpers/hr_words_helper.rb" => "module HrWordsHelper\n  def link_to(*) = 1\n  def orders_path = 1\nend\n",
  "app/helpers/hr_asking_helper.rb" => "module HrAskingHelper\n  def hr_card = HrCard.new(self).to_s\nend\n",
  "app/models/hr_shown.rb" => "module HrShown\n  def button_to(*) = 1\nend\nclass HrShowing\n  def self.run(view) = view.extend(HrShown)\nend\n",
  "app/models/hr_card.rb" => "class HrCard\n  attr_reader :context\n  delegate :link_to, :orders_path, :button_to, :content_tag, to: :context\n  def initialize(context) = @context = context\nend\n",
  "app/models/hr_other.rb" => "class HrOther\n  def self.run(view) = view.define_singleton_method(:content_tag) { |*| 1 }\nend\n"
} }.freeze
CASES = [
  ["HR1 a helper named as Rails' own", nil, "1", "HrCard#link_to"],
  ["HR2 a helper named as a route", nil, "1", "HrCard#orders_path"],
  ["HR3 a view that code extends", nil, "1", "HrCard#button_to"],
  ["HR4 a method of one view", nil, "1", "HrCard#content_tag"]
].freeze
