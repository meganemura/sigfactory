# frozen_string_literal: true

# A mailer that renders a controller's layout as its page, by the name of the
# file in full.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  layout \"givens\"\n\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "x\n",
    "app/views/layouts/givens.html.erb" => "<%= given_of(@given) %>\n",
    "app/mailers/notes_mailer.rb" => <<~RUBY
      class NotesMailer < ActionMailer::Base
        helper GivenHelper

        def note
          @given = "seven"
          mail(to: "a@example.com", from: "b@example.com", subject: "c") { |format| format.html { render(template: "layouts/givens") } }
        end
      end
    RUBY
  }
}.freeze
CASES = [["a layout that a mailer renders as a page", "NotesMailer.note.message.to_s; $given", "\"seven\"", "GivenHelper#given_of"]].freeze
