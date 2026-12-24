# frozen_string_literal: true

# The text of a page that names a CurrentAttributes class (rule G11 of the hand-off): shown to a
# reader it is no code, and `run` pages hand it to eval. In the form of bin/probe. ONLY holds the
# words of the forms to lay in one shop.
page = lambda do |word, erb, more = {}|
  c = word.capitalize
  { "app/models/#{word}.rb" => "class #{c} < ActiveSupport::CurrentAttributes\n  attribute :mark\nend\n",
    "app/models/#{word}keeper.rb" => "class #{c}keeper\n  def fill = #{c}.mark = \"a\"\n  def made = #{c}.mark&.succ\nend\n",
    "app/controllers/#{word}_pages_controller.rb" => "class #{c}PagesController < ActionController::Base\n  def show = nil\nend\n",
    "app/views/#{word}_pages/show.html.erb" => erb }.merge(more)
end
FORMS = {
  "cwa" => ["right, no name on the page", ->(w) { page.(w, "<p>none</p>\n") }, "\"b\""],
  "cwb" => ["right, the name on the page", ->(w) { page.(w, "<p>#{w.capitalize}.mark = 1</p>\n") }, "\"b\""],
  "cwc" => ["a text that the page captures and runs", ->(w) { page.(w, "<% code = capture do %>#{w.capitalize}.mark = 1<% end %>\n<% eval(code) %>\n") }, "2"],
  "cwd" => ["a page that a model runs", ->(w) { page.(w, "#{w.capitalize}.mark = 1\n", "app/models/#{w}runner.rb" => "class #{w.capitalize}runner\n  def run = eval(#{w.capitalize}PagesController.renderer.render(:show))\nend\n") }, "2"]
}.freeze
KEPT = FORMS.slice(*(ENV["ONLY"]&.split(",") || FORMS.keys)).freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => KEPT.map { |word, (_, files, _)| files.(word) }.reduce(:merge) }.freeze
CASES = KEPT.map { |word, (name, _, value)| [name, nil, value, "#{word.capitalize}keeper#made"] }.freeze
