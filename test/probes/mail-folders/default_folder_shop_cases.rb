# frozen_string_literal: true

# A mailer renders another folder's page, since its default names that folder for
# each of its mails. The page's variable is nil there.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  default to: \"a@example.com\", from: \"b@example.com\", subject: \"c\"\n  default template_path: \"givens\"\n  def note = mail(template_name: \"show\")\nend\n"
  }
}.freeze
CASES = [
  ["a mailer whose default names a controller's folder", "$given = :unset; NotesMailer.note.message.to_s; $given", "nil", "GivenHelper#given_of"]
].freeze
