# frozen_string_literal: true

# Ways a mailer or another controller takes a controller's layout, and ways a page calls `assign` (rules 15 and 16).
# One form a shop (ONLY). truth.rb gives Ruby's values.
READ = "<%= given_of(@given) %>\n"
HELPER = "module GivenHelper\n  def given_of(given) = ($given = given)\n%send\n"
MAILER = "class %s < %s\n  helper GivenHelper\n%s  def note\n    @given = \"seven\"\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\")%s\n  end\nend\n"
base = {
  "app/helpers/given_helper.rb" => format(HELPER, ""),
  "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
  "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  layout \"givens\"\n  def show = @given = 7\nend\n",
  "app/views/givens/show.html.erb" => "x\n", "app/views/layouts/givens.html.erb" => READ
}
note = "NotesMailer.note.message.to_s"
seven = "\"seven\""
file = ->(name) { name.gsub(/(?<=[a-z])[A-Z]/) { "_#{_1}" }.downcase }
mailed = ->(lines = "", rest = "", name: "NotesMailer", parent: "ActionMailer::Base") { base.merge("app/mailers/#{file.(name)}.rb" => format(MAILER, name, parent, lines, rest), "app/views/#{file.(name)}/note.html.erb" => "x\n") }
maybe = "class GivensController < ApplicationController\n  def show\n    @given = 7 unless params[:none]\n    @given = nil if params[:none]\n    render layout: false\n  end\nend\n"
drop = ->(text, helper = "") { base.reject { |path, _| path.include?("layouts/") }.merge("app/controllers/givens_controller.rb" => maybe, "app/helpers/given_helper.rb" => format(HELPER, helper), "app/views/givens/show.html.erb" => "<% if @given %><% #{text} %><%= given_of(@given) %><% end %>\n") }
gone = "GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }"
FORMS = {
  "right" => [mailed.("  layout \"notes\"\n").merge("app/views/layouts/notes.html.erb" => "<%= yield %>\n"), gone, "7"],
  "template" => [mailed.("", " { |format| format.html { render(template: \"layouts/givens\") } }"), note, seven],
  "template_name" => [mailed.("", "").transform_values { _1.sub("subject: \"c\")", "subject: \"c\", template_path: \"layouts\", template_name: \"givens\")") }, note, seven],
  "format_layout" => [mailed.("", " { |format| format.html { render(layout: \"givens\") } }"), note, seven],
  "to_prepare" => [mailed.("").merge("config/initializers/mails.rb" => "Rails.application.config.to_prepare { NotesMailer.layout(\"givens\") }\n"), note, seven],
  "parent" => [mailed.("", parent: "BaseMailer").merge("app/mailers/base_mailer.rb" => "class BaseMailer < ActionMailer::Base\n  layout \"givens\"\nend\n"), note, seven],
  "implied" => [mailed.("", name: "Givens").merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n"), "Givens.note.message.to_s", seven],
  "layout_proc" => [mailed.("  layout -> { \"givens\" }\n"), note, seven],
  "action_mailer" => [mailed.("").merge("config/initializers/mails.rb" => "ActiveSupport.on_load(:action_mailer) { layout(\"givens\") }\n"), note, seven],
  "drop_right" => [drop.("1"), gone, "7"],
  "drop_send" => [drop.("send(:assign, { \"given\" => nil })"), gone, "nil"],
  "drop_method" => [drop.("method(:assign).call({ \"given\" => nil })"), gone, "nil"],
  "drop_value" => [drop.("assign(params.to_unsafe_h.slice(\"x\").merge(\"given\" => nil))"), gone, "nil"],
  "drop_helper" => [drop.("wipe", "  def wipe = assign({ \"given\" => nil })\n"), gone, "nil"],
  "drop_object" => [drop.("Wiper.new(self).go").merge("app/models/wiper.rb" => "class Wiper\n  def initialize(page) = @page = page\n  def go = @page.assign({ \"given\" => nil })\nend\n"), gone, "nil"],
  "drop_partial" => [drop.("render(\"givens/wipe\")").merge("app/views/givens/_wipe.html.erb" => "<% assign({ \"given\" => nil }) %>\n"), gone, "nil"]
}.freeze
form = ENV.fetch("ONLY", "right")
files, go, value = FORMS.fetch(form)
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files }.freeze
CASES = [["lay_#{form}", "$given = :unset; #{go}; $given", value, "GivenHelper#given_of"]].freeze
