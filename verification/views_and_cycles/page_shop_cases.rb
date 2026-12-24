# frozen_string_literal: true

# Pages and layouts that write what another page reads, and views that code makes itself (rules 1 and 9).
# One form a shop (ONLY).
READ = "<%= given_of(@given) %>\n"
base = {
  "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
  "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
  "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
  "app/views/givens/show.html.erb" => READ
}
framed = base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  layout \"frame\"\n  before_action { @given = 7 }\n  def show = nil\nend\n",
                    "app/views/givens/show.html.erb" => "x\n", "app/views/layouts/frame.html.erb" => "#{READ}<%= yield %>\n")
rowed = base.merge("app/views/givens/show.html.erb" => "<%= render \"row\" %>\n", "app/views/givens/_row.html.erb" => READ)
maybe = base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = (@given = 7 if params[:id].nil?)\nend\n")
own = ->(text) { base.merge("app/models/given_page.rb" => "class GivenPage\n  def go = #{text}\nend\n") }
page = ->(text) { { "app/views/givens/show.html.erb" => text } }
go = "GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }"
seven = "\"seven\""
view = "ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([Rails.root.join(\"app/views\").to_s]), %s, nil).extend(GivenHelper)"
FORMS = {
  "page_right" => [base, go, "7"],
  "page_right_layout" => [framed, go, "7"],
  "page_right_maybe" => [maybe.merge(page.("<% if @given %><%= given_of(@given) %><% end %>\n")), go, "7"],
  "page_layout_after_page" => [framed.merge(page.("<% @given = \"seven\" %>\n")), go, seven],
  "page_layout_after_partial" => [framed.merge(page.("<%= render \"row\" %>\n"), "app/views/givens/_row.html.erb" => "<% @given = \"seven\" %>\n"), go, seven],
  "page_layout_after_content" => [framed.merge(page.("<% content_for(:a) { @given = \"seven\" } %>\n")), go, seven],
  "page_partial_after_page" => [rowed.merge(page.("<% @given = \"seven\" %><%= render \"row\" %>\n")), go, seven],
  "page_partial_after_partial" => [rowed.merge(page.("<%= render \"wipe\" %><%= render \"row\" %>\n"), "app/views/givens/_wipe.html.erb" => "<% @given = nil %>\n"), go, "nil"],
  "page_partial_after_multi" => [rowed.merge(page.("<% @given, @a = nil, 1 %><%= render \"row\" %>\n")), go, "nil"],
  "page_partial_after_or" => [rowed.merge(page.("<% @given &&= \"seven\" %><%= render \"row\" %>\n")), go, seven],
  "page_partial_after_for" => [rowed.merge(page.("<% for @given in [\"seven\"] do %><%= render \"row\" %><% end %>\n")), go, seven],
  "page_partial_after_pattern" => [rowed.merge(page.("<% [\"seven\"].each_with_index { |one, _| @given = one } %><%= render \"row\" %>\n")), go, seven],
  "page_partial_after_rescue" => [rowed.merge(page.("<% begin; raise \"a\"; rescue => @given; end %><%= render \"row\" %>\n"), "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given.class.name)\nend\n"), go, "\"RuntimeError\""],
  "page_same_line" => [maybe.merge(page.("<% if @given %><% @given = nil %><%= given_of(@given) %><% end %>\n")), go, "nil"],
  "page_partial_between" => [maybe.merge(page.("<% if @given %><%= render \"wipe\" %><%= given_of(@given) %><% end %>\n"), "app/views/givens/_wipe.html.erb" => "<% @given = nil %>\n"), go, "nil"],
  "page_partial_between_named" => [maybe.merge(page.("<% if @given %><%= render %w[wi pe].join %><%= given_of(@given) %><% end %>\n"), "app/views/givens/_wipe.html.erb" => "<% @given = nil %>\n"), go, "nil"],
  "page_capture_later" => [maybe.merge(page.("<% if @given %><% late = -> { given_of(@given) } %><%= render \"wipe\" %><%= late.call %><% end %>\n"), "app/views/givens/_wipe.html.erb" => "<% @given = nil %>\n"), go, "nil"],
  "page_layout_later" => [framed.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  layout \"frame\"\n  before_action { @given = 7 if params[:id].nil? }\n  def show = nil\nend\n",
                                       "app/views/layouts/frame.html.erb" => "<% if @given %><%= yield %><%= render \"givens/wipe\" %><%= given_of(@given) %><% end %>\n", "app/views/givens/_wipe.html.erb" => "<% @given = nil %>\n"), go, "nil"],
  "page_own_view" => [own.("#{format(view, "{ given: \"seven\" }")}.render(template: \"givens/show\")"), "GivenPage.new.go", seven],
  "page_own_view_empty" => [own.("#{format(view, "{}")}.render(template: \"givens/show\")"), "GivenPage.new.go", "nil"],
  "page_own_view_file" => [own.("#{format(view, "{}")}.render(file: Rails.root.join(\"app/views/givens/show.html.erb\").to_s)"), "GivenPage.new.go", "nil"],
  "page_renderer" => [own.("ApplicationController.renderer.new.render(template: \"givens/show\", assigns: { given: \"seven\" })"), "GivenPage.new.go", seven],
  "page_renderer_kept" => [own.("pages.render(template: \"givens/show\", assigns: { given: \"seven\" })\n\n  def pages = ApplicationController.renderer"), "GivenPage.new.go", seven],
  "page_renderer_found" => [own.("[\"Application\", \"Controller\"].join.constantize.render(template: %w[givens show].join(\"/\"), assigns: { given: \"seven\" })"), "GivenPage.new.go", seven],
  "page_text_run" => [own.("ERB.new(File.read(Rails.root.join(\"app/views/givens/show.html.erb\"))).result(binding)\n\n  def given_of(given) = $given = given"), "GivenPage.new.go", "nil"],
  "page_view_context" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    page = view_context\n    render plain: page.render(template: \"givens/show\")\n  end\nend\n"), go.sub("Givens", "Others"), seven],
  "page_view_context_assign" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    page = view_context\n    page.assign(\"given\" => \"seven\")\n    render plain: page.render(template: [\"givens\", \"show\"].join(\"/\"))\n  end\nend\n"), go.sub("Givens", "Others"), seven],
  "page_stream" => [maybe.merge(page.("<% if @given %><% controller.lose %><%= given_of(@given) %><% end %>\n"), "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = (@given = 7 if params[:id].nil?)\n  def lose = @given = nil\nend\n"), go, "7"],
  "page_mail_layout" => [framed.merge("app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  layout \"frame\"\n  def note = mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\")\nend\n", "app/views/notes_mailer/note.html.erb" => "x\n"), "NotesMailer.note.message.to_s", "nil"],
  "page_mail_layout_written" => [framed.merge("app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  layout \"frame\"\n  before_action { @given = \"seven\" }\n  def note = mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\")\nend\n", "app/views/notes_mailer/note.html.erb" => "x\n"), "NotesMailer.note.message.to_s", seven]
}.freeze
form = ENV.fetch("ONLY", "page_right")
files, run, value = FORMS.fetch(form)
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files }.freeze
CASES = [[form, "$given = :unset; #{run}; $given", value, "GivenHelper#given_of"]].freeze
