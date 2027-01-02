# frozen_string_literal: true

# A partial with no strict locals gives its local `card` to `Kept::<Form>.new`.
# The page renders the partial once with an order written out, and a hash of options
# passes 1 in a way that no render shows. So the type of the parameter holds
# 1, or there is none. Each form leaves the locals of every partial
# untyped, so the file is apart from the others.
FORMS = {
  "Spacer" => "options = { partial: \"cards/plain\", collection: [1, 2], spacer_template: [\"cards\", \"spacer\"].join(\"/\"), locals: { card: 1 } }; render(options)",
  "Layout" => "options = { layout: [\"cards\", \"layout\"].join(\"/\"), locals: { card: 1 } }; render(options) { \"x\" }"
}.freeze
pages = FORMS.to_h { |form, other| ["app/views/cards/show_#{form.downcase}.html.erb", "<%= render \"cards/#{form.downcase}\", card: Order.new %>\n<%= #{other} %>\n"] }
partials = FORMS.to_h { |form, _| ["app/views/cards/_#{form.downcase}.html.erb", "<% Kept::#{form}.new(card) %>\n"] }
SHOP = {
  "write" => pages.merge(partials).merge(
    "app/views/cards/_plain.html.erb" => "<p></p>\n",
    "app/helpers/cards_helper.rb" => "module CardsHelper\n  def plain = 1\nend\n",
    "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\n  layout false\n#{FORMS.keys.map { "  def show_#{_1.downcase} = nil\n" }.join}end\n",
    "app/models/kept.rb" => "module Kept\n#{FORMS.keys.map { "  class #{_1}\n    def initialize(card)\n      @card = card\n    end\n    def card = @card\n  end\n" }.join}end\n"
  )
}.freeze
CASES = FORMS.keys.map { |form| [form, nil, "1", "Kept::#{form}#initialize(card)"] }.freeze
