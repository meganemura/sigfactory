# frozen_string_literal: true

# A mailer that stays in its own folder takes no type away, though it names a header
# by a computed key.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  default to: \"a@example.com\", from: \"b@example.com\", subject: \"c\"\n  def note\n    headers[\"X-\#{action_name}\"] = \"1\"\n    mail(subject: \"d\")\n  end\nend\n",
    "app/views/notes_mailer/note.text.erb" => "note\n"
  }
}.freeze
CASES = [
  ["a page beside a mailer with a folder of its own (right)", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "7", "GivenHelper#given_of"]
].freeze
