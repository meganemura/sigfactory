# frozen_string_literal: true

# A partial with no strict locals gives its local `card` to `Kept::<Form>.new`.
# Each page renders the partial once with an order written out, and once in
# another form that passes 1. So the type of each parameter holds 1, or there
# is none. `Path` passes an object of another class. These forms have a file of their own, since one that
# hides what it renders leaves the locals of every partial untyped.
FORMS = {
  "Path" => "render partial: Kept::OfPath.new, as: :card",
  "Merged" => "render partial: \"cards/merged\", locals: { card: 2 }.merge(card: 1)",
  "Splat" => "render \"cards/splat\", **{ card: 1 }",
  "Local" => "locals = { card: 1 }; render(partial: \"cards/local\", locals:)",
  "Joined" => "render [\"cards\", \"joined\"].join(\"/\"), card: 1",
  "Sent" => "send(:render, \"cards/sent\", card: 1)",
  "Data" => "options = { partial: [\"cards\", \"data\"].join(\"/\"), locals: { card: 1 } }; render(options)",
  "Assigned" => "options = { partial: \"cards/assigned\" }; options[:locals] = { card: 1 }; render(options)"
}.freeze
pages = FORMS.to_h do |form, other|
  name = form.downcase
  ["app/views/cards/show_#{name}.html.erb", "<%= render \"cards/#{name}\", card: Order.new %>\n<%= #{other || "nil"} %>\n"]
end
partials = FORMS.to_h do |form, _|
  ["app/views/cards/_#{form.downcase}.html.erb", "#{"<% card = 1 %>" if form == "Written"}<% Kept::#{form}.new(card) %>\n"]
end
SHOP = {
  "write" => pages.merge(partials).merge(
    "app/views/cards/_plain.html.erb" => "<p></p>\n",
    "app/helpers/cards_helper.rb" => "module CardsHelper\n  def render_helper_card = render(\"cards/helper\", card: 1)\nend\n",
    "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\n  layout false\n#{FORMS.keys.map { "  def show_#{_1.downcase} = nil\n" }.join}end\n",
    "app/models/kept.rb" => "module Kept\n  class OfPath\n    def to_partial_path = \"cards/path\"\n    def to_model = self\n  end\n#{FORMS.keys.map { "  class #{_1}\n    def initialize(card)\n      @card = card\n      SEEN[self.class.name] ||= []\n      SEEN[self.class.name] << card\n    end\n    def card = @card\n  end\n" }.join}  SEEN = {}\nend\n"
  )
}.freeze
PASSED = { "Path" => "Instance[%w[Kept::OfPath Object BasicObject]]" }.freeze
CASES = FORMS.keys.map { |form| [form, nil, PASSED.fetch(form, "1"), "Kept::#{form}#initialize(card)"] }.freeze
