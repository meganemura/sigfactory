# frozen_string_literal: true

# A mailer names a controller's layout, so the layout reads the mailer's variable too.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  layout \"givens\"\n  def show = @given = 7\nend\n",
    "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  layout \"givens\"\n  def note\n    @given = \"seven\"\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\")\n  end\nend\n",
    "app/views/givens/show.html.erb" => "x\n",
    "app/views/notes_mailer/note.html.erb" => "x\n",
    "app/views/layouts/givens.html.erb" => "<%= given_of(@given) %><%= yield %>\n"
  }
}.freeze

CASES = [
  ["A mailer names a controller's layout", "$given = :unset; NotesMailer.note.message.to_s; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
