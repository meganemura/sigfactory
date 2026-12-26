# frozen_string_literal: true

# A page of a mailer mixes a helper into its own view, where another helper of
# the mailer's answers the name.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/controllers/hp_pages_controller.rb" => "class HpPagesController < ActionController::Base\nend\n",
    "app/helpers/hp_words_helper.rb" => "module HpWordsHelper\n  def hpword = \"a\"\nend\n",
    "app/helpers/hp_ask_helper.rb" => "module HpAskHelper\n  def hpask = hpword\n  def hpcard = Hpcard.new(self)\nend\n",
    "app/models/hpcard.rb" => "class Hpcard\n  attr_reader :context\n  delegate :hpword, to: :context\n  def initialize(context) = @context = context\nend\n",
    "app/models/hp_loud_helper.rb" => "module HpLoudHelper\n  def hpword = 1\nend\n",
    "app/mailers/hp_mailer.rb" => "class HpMailer < ActionMailer::Base\n  helper :hp_loud\n  def note = mail(to: \"a@b.c\", from: \"a@b.c\", subject: \"x\")\nend\n",
    "app/views/hp_mailer/note.html.erb" => "<% extend HpAskHelper %>\n<%= hpask %>\n"
  }
}.freeze
CASES = [["a page that extends its view, asked", nil, "1", "HpAskHelper#hpask"], ["a page that extends its view, handed", nil, "1", "Hpcard#hpword"]].freeze
