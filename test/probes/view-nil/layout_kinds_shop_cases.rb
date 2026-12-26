# frozen_string_literal: true

# Each kind has a layout of its own, so neither reads the other's variable, and the type stays.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  layout \"givens\"\n  before_action { @other = 1 }\n  def show = @given = 7\nend\n",
    "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  layout \"notes\"\n  def note\n    @given = \"seven\"\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\")\n  end\nend\n",
    "app/views/givens/show.html.erb" => "x\n",
    "app/views/notes_mailer/note.html.erb" => "x\n",
    "app/views/layouts/notes.html.erb" => "<%= yield %>\n",
    "app/views/layouts/givens.html.erb" => "<%= given_of(@given) %><%= yield %>\n"
  }
}.freeze

CASES = [
  ["Each kind has a layout of its own", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "7", "GivenHelper#given_of"]
].freeze
