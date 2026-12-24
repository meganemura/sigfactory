# frozen_string_literal: true

# One booted shop a form (ONLY). GivensController writes `@given = 7`, and its page or its partial hands it
# to GivenHelper#given_of. Each form is another way for the page to see another value: another controller
# that runs it (run_*), another way to its partial (row_*), and a write between a test and the read (drop_*).
HELPER = "module GivenHelper\n  def given_of(given) = ($given = given)\n%send\n"
GIVENS = "class GivensController < ApplicationController\n  def show = @given = 7\n%send\n"
OTHERS = "class OthersController < ApplicationController\n%s  def show = @given = \"seven\"\nend\n"
MAYBE = "class GivensController < ApplicationController\n  def show\n    @given = 7 unless params[:none]\n    @given = nil if params[:none]\n    render layout: false\n  end\nend\n"
APP = "class ApplicationController < ActionController::Base\n  helper GivenHelper\n%send\n"
READ = "<%= given_of(@given) %><%= yield %>\n"
GO = ->(name = "Others", action = "show", env = "/") { "#{name}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"#{env}\"))[2].each { }" }
base = { "app/helpers/given_helper.rb" => format(HELPER, ""), "app/controllers/application_controller.rb" => format(APP, ""), "app/controllers/givens_controller.rb" => format(GIVENS, ""), "app/views/givens/show.html.erb" => READ }
row = base.merge("app/views/givens/show.html.erb" => "<%= render \"row\" %>\n", "app/views/givens/_row.html.erb" => READ, "app/controllers/others_controller.rb" => format(OTHERS, ""), "app/views/others/show.html.erb" => "x\n")
drop = base.merge("app/controllers/givens_controller.rb" => MAYBE, "app/views/givens/show.html.erb" => "<% if @given %><% drop_given %><%= given_of(@given) %><% end %>\n")
other = ->(text, more = {}) { row.merge({ "app/views/others/show.html.erb" => text }, more) }
helps = ->(text) { { "app/helpers/given_helper.rb" => format(HELPER, text) } }
seven = "\"seven\""
FORMS = {
  "right" => [base, GO.("Givens"), "7"],
  "right_row" => [row, GO.("Givens"), "7"],
  "right_drop" => [drop.merge("app/views/givens/show.html.erb" => "<% if @given %><%= given_of(@given) %><% end %>\n"), GO.("Givens"), "7"],
  # another controller, or the same one with another value
  "run_path" => [base.merge("app/controllers/others_controller.rb" => format(OTHERS, "  def self.controller_path = \"givens\"\n")), GO.(), seven],
  "run_prefixes" => [base.merge("app/controllers/others_controller.rb" => format(OTHERS, "  def self.local_prefixes = [\"givens\"]\n")), GO.(), seven],
  "run_child" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < GivensController\n  def show = @given = \"seven\"\nend\n"), GO.(), seven],
  "run_child_nothing" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < GivensController\n  def show = nil\nend\n"), GO.(), "nil"],
  "run_implicit" => [base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def index\n    @given = 7\n    render :show\n  end\nend\n"), GO.("Givens"), "nil"],
  "run_rescue" => [base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  rescue_from(ArgumentError) { render :show }\n  before_action { raise ArgumentError if params[:no] }\n  def show = @given = 7\nend\n"), GO.("Givens", "show", "/?no=1"), "nil"],
  "run_action_missing" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, "  def action_missing(*) = render(:show)\n")), GO.("Givens", "gone"), "nil"],
  "run_process" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    render [\"givens\", \"show\"].join(\"/\")\n  end\nend\n"), GO.(), seven],
  "run_default_method" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show = @given = \"seven\"\n  def default_render(*) = render(template: \"given\" + \"s/show\")\nend\n"), GO.(), seven],
  "run_options" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    render\n  end\n  private def _normalize_options(options)\n    options[:template] = %w[givens show].join(\"/\")\n    super\n  end\nend\n"), GO.(), seven],
  "run_responder" => [base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    respond_to { |format| format.html { render(**page) } }\n  end\n  private def page = { template: %w[givens show].join(\"/\") }\nend\n"), GO.(), seven],
  "run_view_assigns" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, "  define_method(:view_assigns) { super().merge(\"given\" => \"seven\") }\n")), GO.("Givens"), seven],
  "run_view_assigns_def" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, "  def view_assigns = super.merge(\"given\" => \"seven\")\n")), GO.("Givens"), seven],
  "run_view_assigns_module" => [base.merge("app/controllers/application_controller.rb" => format(APP, "  include(Module.new { define_method(:view_assigns) { super().merge(\"given\" => \"seven\") } })\n")), GO.("Givens"), seven],
  "run_layout" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, "  layout \"frame\"\n"), "app/views/givens/show.html.erb" => "x\n", "app/views/layouts/frame.html.erb" => READ, "app/controllers/others_controller.rb" => format(OTHERS, "  layout \"frame\"\n"), "app/views/others/show.html.erb" => "x\n"), GO.(), seven],
  "run_layout_method" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, "  layout \"givens\"\n"), "app/views/givens/show.html.erb" => "x\n", "app/views/layouts/givens.html.erb" => READ, "app/controllers/others_controller.rb" => format(OTHERS, "  layout :frame\n  def frame = \"GIVENS\".downcase\n"), "app/views/others/show.html.erb" => "x\n"), GO.(), seven],
  "run_layout_mailer" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, "  layout \"givens\"\n"), "app/views/givens/show.html.erb" => "x\n", "app/views/layouts/givens.html.erb" => READ,
                                     "app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  layout \"givens\"\n  def note\n    @given = \"seven\"\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\")\n  end\nend\n", "app/views/notes_mailer/note.html.erb" => "x\n"), "NotesMailer.note.message.to_s", seven],
  "run_mail_template" => [base.merge("app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  def note\n    @given = \"seven\"\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\", template_path: \"givens\", template_name: \"show\")\n  end\nend\n"), "NotesMailer.note.message.to_s", seven],
  "run_class_render" => [base.merge("app/models/given_page.rb" => "class GivenPage\n  def self.go = GivensController.render(:show)\nend\n"), "GivenPage.go", "nil"],
  "run_class_render_assigns" => [base.merge("app/models/given_page.rb" => "class GivenPage\n  def self.go = GivensController.render(:show, **{ assigns: { given: \"seven\" } })\nend\n"), "GivenPage.go", seven],
  # another way to the partial
  "row_own_helper" => [other.("<%= put_row %>\n", helps.("  def put_row = render([\"givens\", \"row\"].join(\"/\"))\n")), GO.(), seven],
  "row_tap" => [other.("<%= tap { |view| break KeptRow.new(view).show([\"givens\", \"row\"].join(\"/\")) } %>\n", "app/models/kept_row.rb" => "class KeptRow\n  def initialize(page) = @page = page\n\n  def show(name) = @page.render(name)\nend\n"), GO.(), seven],
  "row_then" => [other.("<%= self.then { |page| KeptRow.new(page).show([\"givens\", \"row\"].join(\"/\")) } %>\n", "app/models/kept_row.rb" => "class KeptRow\n  def initialize(page) = @page = page\n\n  def show(name) = @page.render(name)\nend\n"), GO.(), seven],
  "row_form_builder" => [other.("<%= form_with(url: \"/\", builder: RowBuilder) { |form| form.row([\"givens\", \"row\"].join(\"/\")) } %>\n", "app/models/row_builder.rb" => "class RowBuilder < ActionView::Helpers::FormBuilder\n  def row(name) = @template.render(name)\nend\n"), GO.(), seven],
  "row_form_builder_default" => [other.("<%= form_with(url: \"/\") { |form| form.row([\"givens\", \"row\"].join(\"/\")) } %>\n", "app/models/row_builder.rb" => "class RowBuilder < ActionView::Helpers::FormBuilder\n  def row(name) = @template.render(name)\nend\n", "app/controllers/others_controller.rb" => format(OTHERS, "  default_form_builder \"RowBuilder\"\n")), GO.(), seven],
  "row_renderer_constant" => [other.("x\n", "app/models/kept_row.rb" => "class KeptRow\n  PAGES = ApplicationController.renderer\n\n  def show(name) = PAGES.render(partial: name)\nend\n"), "KeptRow.new.show(\"givens/row\")", "nil"],
  "row_attr" => [other.("<%= render @above %>\n", "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  attr_accessor :above\n\n  def index = @above = \"others/other\"\n\n  def show\n    @given = \"seven\"\n    self.above = [\"givens\", \"row\"].join(\"/\")\n  end\nend\n"), GO.(), seven],
  "row_grown" => [other.("<%= render @above %>\n", "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    @above = \"givens/\"\n    @above << \"row\"\n  end\nend\n"), GO.(), seven],
  "row_replaced" => [other.("<%= render @above %>\n", "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    @above = \"others/other\"\n    @above.sub!(\"others/other\", %w[givens row].join(\"/\"))\n  end\nend\n"), GO.(), seven],
  "row_hash_changed" => [other.("<%= render(**@above) %>\n", "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @given = \"seven\"\n    @above = { partial: \"others/other\" }\n    @above[:partial] = %w[givens row].join(\"/\")\n  end\nend\n"), GO.(), seven],
  "row_block_name" => [other.("<%= put_row { %w[givens row].join(\"/\") } %>\n", helps.("  def put_row = render(yield)\n")), GO.(), seven],
  "row_helper_changed" => [other.("<%= put_row(\"others/other\") %>\n", helps.("  def put_row(name)\n    name = %w[givens row].join(\"/\")\n    render(name)\n  end\n")), GO.(), seven],
  "row_helper_default" => [other.("<%= put_row %>\n", helps.("  def put_row(name = %w[givens row].join(\"/\")) = render(name)\n")), GO.(), seven],
  "row_helper_in_place" => [other.("<%= put_row(\"others/other\") %>\n", helps.("  def put_row(name)\n    name.replace(%w[givens row].join(\"/\"))\n    render(name)\n  end\n")), GO.(), seven],
  "row_helper_literal" => [other.("<%= put_row(\"others/other\") %>\n", helps.("  def put_row(name) = render(name)\n").merge("app/views/others/_other.html.erb" => "x\n")), GO.("Givens"), "7"],
  "row_of_a_layout" => [other.("<%= render(layout: %w[givens row].join(\"/\")) { \"x\" } %>\n"), GO.(), seven],
  "row_spacer" => [other.("<%= render(partial: \"others/other\", collection: [1, 2], spacer_template: %w[givens row].join(\"/\")) %>\n", "app/views/others/_other.html.erb" => "x\n", "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n"), GO.(), seven],
  "row_in_mail" => [row.merge("app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  def note\n    @given = \"seven\"\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"c\") { |format| format.html { render(partial: %w[givens row].join(\"/\")) } }\n  end\nend\n"), "NotesMailer.note.message.to_s", seven],
  "row_model_name" => [base.merge("app/controllers/givens_controller.rb" => format(GIVENS, ""), "app/views/givens/show.html.erb" => "<%= render \"given\" %>\n", "app/views/givens/_given.html.erb" => READ,
                                  "app/models/kept_thing.rb" => "class KeptThing < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.model_name = ActiveModel::Name.new(self, nil, \"Given\")\nend\n",
                                  "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show\n    @thing = KeptThing.new\n    @given = \"seven\"\n  end\nend\n", "app/views/others/show.html.erb" => "<%= render @thing %>\n"), GO.(), seven],
  # a write between the test and the read
  "drop_helper" => [drop.merge(helps.("  def drop_given = @given = nil\n")), GO.("Givens"), "nil"],
  "drop_two" => [drop.merge(helps.("  def drop_given = (@given, _ = nil, 1)\n")), GO.("Givens"), "nil"],
  "drop_defined" => [drop.merge(helps.("  define_method(:drop_given) { @given = nil }\n")), GO.("Givens"), "nil"],
  "drop_text" => [drop.merge(helps.("  module_eval(\"def drop_given = @given = nil\")\n")), GO.("Givens"), "nil"],
  "drop_eval" => [drop.merge(helps.("  def drop_given = eval(\"@given = nil\")\n")), GO.("Givens"), "nil"],
  "drop_base" => [drop.merge("config/initializers/drops.rb" => "class ActionView::Base\n  def drop_given = @given = nil\nend\n"), GO.("Givens"), "nil"],
  "drop_base_eval" => [drop.merge("config/initializers/drops.rb" => "ActionView::Base.class_eval do\n  def drop_given = @given = nil\nend\n"), GO.("Givens"), "nil"],
  "drop_on_load" => [drop.merge("config/initializers/drops.rb" => "ActiveSupport.on_load(:action_view) do\n  def drop_given = @given = nil\nend\n"), GO.("Givens"), "nil"],
  "drop_rails_module" => [drop.merge("config/initializers/drops.rb" => "module ActionView::Helpers::TextHelper\n  def drop_given = @given = nil\nend\n"), GO.("Givens"), "nil"],
  "drop_object" => [drop.merge("app/models/dropper.rb" => "class Dropper < SimpleDelegator\n  def go = instance_eval { __getobj__.wipe }\nend\n", "app/views/givens/show.html.erb" => "<% if @given %><% Dropper.new(self).go %><%= given_of(@given) %><% end %>\n").merge(helps.("  def wipe = @given = nil\n")), GO.("Givens"), "nil"],
  "drop_assign" => [drop.merge("app/views/givens/show.html.erb" => "<% if @given %><% assign({ \"given\" => nil }) %><%= given_of(@given) %><% end %>\n"), GO.("Givens"), "nil"],
  "drop_block" => [drop.merge("app/models/dropper.rb" => "class Dropper\n  def self.go(page) = page.instance_exec { @given = nil }\nend\n", "app/views/givens/show.html.erb" => "<% if @given %><% Dropper.go(self) %><%= given_of(@given) %><% end %>\n"), GO.("Givens"), "nil"],
  "drop_block_on_other" => [drop.merge("app/models/dropper.rb" => "class Dropper\n  def self.go(&) = new.instance_exec(&)\nend\n", "app/views/givens/show.html.erb" => "<% if @given %><%= given_of(Dropper.go { @given }) %><% end %>\n"), GO.("Givens"), "nil"],
  "drop_block_whole" => [drop.merge("app/models/dropper.rb" => "class Dropper\n  def self.go(page, &) = new.instance_exec(page, &)\nend\n", "app/views/givens/show.html.erb" => "<% if @given %><% Dropper.go(self) { |page| page.given_of(@given) } %><% end %>\n"), GO.("Givens"), "nil"]
}.freeze
form = ENV.fetch("ONLY", "right")
files, go, value = FORMS.fetch(form)
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files }.freeze
RUN = "$given = :unset; #{go}; $given"
CASES = [[form, RUN, value, "GivenHelper#given_of"]].freeze
