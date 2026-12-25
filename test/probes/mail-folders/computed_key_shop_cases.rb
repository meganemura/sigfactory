# frozen_string_literal: true

# The same by a key of the mail's hash that no text spells.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  default to: \"a@example.com\", from: \"b@example.com\", subject: \"c\"\n  def note\n    given = { \"template_name\" => \"show\" }\n    given[\"template_\#{:path}\"] = \"givens\"\n    mail(given.symbolize_keys)\n  end\nend\n"
  }
}.freeze
CASES = [
  ["a mail whose folder has a computed key", "$given = :unset; NotesMailer.note.message.to_s; $given", "nil", "GivenHelper#given_of"]
].freeze
