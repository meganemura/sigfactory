# frozen_string_literal: true

# The same by a name that the mailer gives itself.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  default to: \"a@example.com\", from: \"b@example.com\", subject: \"c\"\n  def self.mailer_name = \"givens\"\n  def show = mail\nend\n"
  }
}.freeze
CASES = [
  ["a mailer with the name of a controller's folder", "$given = :unset; NotesMailer.show.message.to_s; $given", "nil", "GivenHelper#given_of"]
].freeze
