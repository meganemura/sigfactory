# frozen_string_literal: true

# A partial with no strict locals gives its local `card` to `Kept::<Form>.new`.
# The page renders the partial once with an order written out, and an action
# renders the partial's own file as a page, with 1. So the type of the
# parameter holds 1, or there is none.
FORMS = {
  "Path" => "render \"cards/_path\", locals: { card: 1 }",
  "Act" => "render action: :_act, locals: { card: 1 }",
  "Named" => "render :_named, locals: { card: 1 }",
  "Text" => "render \"_text\", locals: { card: 1 }",
  "Tmpl" => "render template: \"cards/_tmpl\", locals: { card: 1 }"
}.freeze
pages = FORMS.to_h { |form, _| ["app/views/cards/show_#{form.downcase}.html.erb", "<%= render \"cards/#{form.downcase}\", card: Order.new %>\n"] }
partials = FORMS.to_h { |form, _| ["app/views/cards/_#{form.downcase}.html.erb", "<% Kept::#{form}.new(card) %>\n"] }
actions = FORMS.map { |form, other| "  def show_#{form.downcase} = nil\n  def #{form.downcase} = #{other}\n" }.join
SHOP = {
  "write" => pages.merge(partials).merge(
    "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\n  layout false\n#{actions}end\n",
    "app/models/kept.rb" => "module Kept\n#{FORMS.keys.map { "  class #{_1}\n    def initialize(card)\n      @card = card\n    end\n    def card = @card\n  end\n" }.join}end\n"
  )
}.freeze
CASES = FORMS.keys.map { |form| [form, nil, "1", "Kept::#{form}#initialize(card)"] }.freeze
