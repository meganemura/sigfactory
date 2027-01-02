# frozen_string_literal: true

# A partial with no strict locals gives its local `card` to `Kept::<Form>.new`.
# Each page renders the partial once with an order written out, and once in
# another form that passes 1. So the type of each parameter holds 1, or there
# is none. Only the control renders its partial with orders alone.
FORMS = {
  "Control" => nil,
  "Hash" => "render partial: \"cards/hash\", locals: { card: 1 }",
  "Named" => "render \"cards/named\", card: 1",
  "Folder" => "render \"folder\", card: 1",
  "Options" => "render({ partial: \"cards/options\", locals: { card: 1 } })",
  "Object" => "render partial: \"cards/object\", object: 1, as: :card",
  "Each" => "render partial: \"cards/each\", collection: [1], as: :card",
  "Spacer" => "render partial: \"cards/plain\", collection: [1, 2], spacer_template: \"cards/spacer\", locals: { card: 1 }",
  "Layout" => "render(layout: \"cards/layout\", locals: { card: 1 }) { \"x\" }",
  "Helper" => "render_helper_card",
  "Outside" => "CardsController.render(partial: \"cards/outside\", locals: { card: 1 })",
  "Renderer" => "CardsController.renderer.render(partial: \"cards/renderer\", locals: { card: 1 })",
  "Written" => nil,
  "Changed" => "render \"cards/changed\", card: 1 if card = 1",
  "Kwblock" => nil,
  "Tap" => "[self].first.render(\"cards/tap\", card: 1)"
}.freeze
pages = FORMS.to_h do |form, other|
  name = form.downcase
  ["app/views/cards/show_#{name}.html.erb", "<%= render \"cards/#{name}\", card: Order.new %>\n<%= #{other || "nil"} %>\n"]
end
partials = FORMS.to_h do |form, _|
  ["app/views/cards/_#{form.downcase}.html.erb", "#{{ "Written" => "<% card = 1 %>", "Kwblock" => "<% each_card(1) { |card:| Kept::Kwblock.new(card) } %>" }[form]}<% Kept::#{form}.new(card) %>\n"]
end
SHOP = {
  "write" => pages.merge(partials).merge(
    "app/views/cards/_plain.html.erb" => "<p></p>\n",
    "app/helpers/cards_helper.rb" => "module CardsHelper\n  def render_helper_card = render(\"cards/helper\", card: 1)\n  def each_card(one) = yield(card: one)\nend\n",
    "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\n  layout false\n#{FORMS.keys.map { "  def show_#{_1.downcase} = nil\n" }.join}end\n",
    "app/models/kept.rb" => "module Kept\n#{FORMS.keys.map { "  class #{_1}\n    def initialize(card)\n      @card = card\n      SEEN[self.class.name] ||= []\n      SEEN[self.class.name] << card\n    end\n    def card = @card\n  end\n" }.join}  SEEN = {}\nend\n"
  )
}.freeze
ORDER = %w[Order ApplicationRecord ActiveRecord::Base Object BasicObject].freeze
PASSED = { "Control" => "Instance[#{ORDER.inspect}]" }.freeze
CASES = FORMS.keys.map { |form| [form, nil, PASSED.fetch(form, "1"), "Kept::#{form}#initialize(card)"] }.freeze
