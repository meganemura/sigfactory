# frozen_string_literal: true

# Ways around three rules that take a type away: a method that a callback runs before the variable is written, a page
# that code far from its controller renders, and a query that something else answers. ONLY names a form; ONLY=callbacks
# puts all forms of the first kind into one Shop, each in a controller of its own. ../views_and_cycles/truth.rb gives Ruby's values.
dispatch = ->(name, action, more = "") { "c = #{name}Controller.new; #{more}begin; c.dispatch(:#{action}, ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")), ActionDispatch::Response.new); rescue ArgumentError; nil; end" }
callback = lambda do |name, body, action: "show", run: nil, more: {}, value: "nil", head: "ActionController::Base"|
  klass = name.split("_").map(&:capitalize).join
  text = "class #{klass}Controller < #{head}\n#{body}\n  def copy\n    $got ||= [@given]\n    @given\n  end\nend\n".gsub("KLASS", klass)
  [{ "app/controllers/#{name}_controller.rb" => text }.merge(more.transform_keys { _1.gsub("NAME", name) }.transform_values { _1.gsub("KLASS", klass) }), "$got = nil; #{run || dispatch.(klass, action)}; $given = $got&.first", value, "#{klass}Controller#copy"]
end
load_ = "  def load = @given = 7\n  def show = (head(:ok) unless performed?)\n"
early = "  def stop_early = render(plain: \"x\", layout: true)\n"
callbacks = {
  "cb_right" => ["  before_action :load\n  before_action :copy\n#{load_}", { value: "7" }],
  "cb_prepended" => ["  before_action :load\n  prepend_before_action :copy\n#{load_}", {}],
  "cb_block" => ["  before_action { copy }\n  before_action :load\n#{load_}", {}],
  "cb_lambda" => ["  before_action -> { copy }\n  before_action :load\n#{load_}", {}],
  "cb_sent" => ["  before_action { |c| c.public_send([\"co\", \"py\"].join) }\n  before_action :load\n#{load_}", {}],
  "cb_parent" => ["  before_action :load\n#{load_}", { head: "KLASSBase", more: { "app/controllers/NAME_base.rb" => "class KLASSBase < ActionController::Base\n  before_action :set_up\n  def set_up = copy\n  def copy = nil\nend\n" } }],
  "cb_only" => ["  before_action :copy, only: :show\n  before_action :load, except: :show\n#{load_}  def index = head(:ok)", {}],
  "cb_skipped" => ["  before_action :load\n  skip_before_action :load, only: :index\n#{load_}  def index\n    copy\n    head :ok\n  end", { action: "index" }],
  "cb_splat" => ["  before_action(*%i[copy load])\n#{load_}", {}],
  "cb_each" => ["  %i[copy load].each { |one| before_action one }\n#{load_}", {}],
  "cb_object" => ["  before_action KLASSCopier\n  before_action :load\n#{load_}", { more: { "app/models/NAME_copier.rb" => "class KLASSCopier\n  def self.before(controller) = controller.copy\nend\n" } }],
  "cb_concern" => ["  include KLASSCopies\n  before_action :load\n#{load_}", { more: { "app/controllers/concerns/NAME_copies.rb" => "module KLASSCopies\n  extend ActiveSupport::Concern\n  included { before_action :copy }\nend\n" } }],
  "cb_layout" => ["  before_action :stop_early\n  before_action :load\n  layout :copy\n#{load_}#{early}", {}],
  "cb_helper" => ["  before_action :stop_early\n  before_action :load\n  helper_method :copy\n#{load_}  def stop_early = render(inline: \"<% copy %>x\")", {}],
  "cb_rescue_block" => ["  rescue_from(ArgumentError) { copy; head :ok }\n  before_action { raise ArgumentError }\n  before_action :load\n#{load_}", {}],
  "cb_process" => ["  before_action :load\n  def process_action(*)\n    copy\n    super\n  end\n#{load_}", {}],
  "cb_new" => ["  before_action :load\n  def initialize\n    super\n    copy\n  end\n#{load_}", {}],
  "cb_ensure" => ["  before_action :fail_first\n  before_action :load\n  def fail_first\n    raise ArgumentError\n  ensure\n    copy\n  end\n#{load_}", {}],
  "cb_after_halt" => ["  around_action :around\n  before_action :stop_early\n  before_action :load\n  def around\n    yield\n    copy\n  end\n#{load_}#{early.sub(", layout: true", "")}", {}],
  "cb_url" => ["  before_action { url_for(controller: \"asks\", action: \"x\") rescue nil }\n  before_action :load\n  def default_url_options = (copy; {})\n#{load_}", {}],
  "cb_csrf" => ["  protect_from_forgery with: :exception, prepend: true, if: :copy\n  before_action :load\n#{load_}", {}],
  "cb_format" => ["  before_action :load\n  before_action(:copy, if: -> { copy; true })\n  prepend_before_action(if: :copy) { nil }\n#{load_}", {}],
  "cb_changed" => ["  before_action :load\n#{load_}", { run: "ChangedLater.go; #{dispatch.("CbChanged", "show")}", more: { "app/models/changed_later.rb" => "class ChangedLater\n  def self.go = CbChangedController.prepend_before_action(:copy)\nend\n" } }],
  "cb_production" => ["  before_action :load\n  prepend_before_action(:copy) if Rails.env.production?\n#{load_}", { run: "CbProductionController.prepend_before_action(:copy); #{dispatch.("CbProduction", "show")}" }]
}.to_h { |name, (body, options)| [name, callback.(name, body, **options)] }

read = "<%= given_of(@given) %>\n"
base = {
  "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
  "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
  "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
  "app/views/givens/show.html.erb" => read
}
others = ->(body, more = {}) { base.merge("app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n#{body}\nend\n").merge(more) }
notes = ->(body) { base.merge("app/mailers/notes_mailer.rb" => "class NotesMailer < ActionMailer::Base\n  helper GivenHelper\n  default to: \"a@example.com\", from: \"b@example.com\", subject: \"c\"\n#{body}\nend\n") }
ask = ->(name) { "#{name}Controller.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }" }
note = "NotesMailer.note.message.to_s"
wrong = ->(files, run, value = "nil") { [files, "$given = :unset; #{run}", value, "GivenHelper#given_of"] }
pages = {
  "page_right" => wrong.(base, ask.("Givens"), "7"),
  "page_computed" => wrong.(others.("  def show = render([\"givens\", \"show\"].join(\"/\"))"), ask.("Others")),
  "page_template" => wrong.(others.("  def show = render(template: name)\n  private def name = [\"givens\", \"show\"].join(\"/\")"), ask.("Others")),
  "page_options" => wrong.(others.("  def show = render(**given_options)\n  private def given_options = { template: \"givens/show\" }"), ask.("Others")),
  "page_to_string" => wrong.(others.("  def show = head(render_to_string([\"givens\", \"show\"].join(\"/\")) ? :ok : :no_content)"), ask.("Others")),
  "page_sent" => wrong.(others.("  def show = send(:render, [\"givens\", \"show\"].join(\"/\"))"), ask.("Others")),
  "page_path" => wrong.(others.("  def self.controller_path = \"givens\"\n  def show = nil"), ask.("Others")),
  "page_folder" => wrong.(others.("  def show = render(\"show\")\n  private def _prefixes = [\"givens\"]"), ask.("Others")),
  "page_view_folder" => wrong.(others.("  prepend_view_path Rails.root.join(\"app/views/elsewhere\").to_s\n  def show = nil", "app/views/elsewhere/others/show.html.erb" => "<%= render template: path_of %>\n", "app/helpers/path_helper.rb" => "module PathHelper\n  def path_of = %w[givens show].join(\"/\")\nend\n"), ask.("Others")),
  "page_view_kept" => wrong.(others.("  def show = @page = %w[givens show].join(\"/\")", "app/views/others/show.html.erb" => "<%= render template: @page %>\n"), ask.("Others")),
  "page_service" => wrong.(base.merge("app/models/page_maker.rb" => "class PageMaker\n  def go(name) = ApplicationController.render(name)\nend\n"), "PageMaker.new.go(\"givens/show\")"),
  "page_service_kept" => wrong.(base.merge("app/models/page_maker.rb" => "class PageMaker\n  def initialize(renderer) = @renderer = renderer\n  def go(name) = @renderer.render(name)\nend\n"), "PageMaker.new(ApplicationController.renderer).go(\"givens/show\")"),
  "mail_literal" => wrong.(notes.("  def note = mail(template_path: \"givens\", template_name: \"show\")"), note),
  "mail_splat" => wrong.(notes.("  def note = mail(**place)\n  private def place = { template_path: \"givens\", template_name: \"show\" }"), note),
  "mail_strings" => wrong.(notes.("  def note\n    given = { \"template_name\" => \"show\" }\n    given[\"template_\#{:path}\"] = \"givens\"\n    mail(given.symbolize_keys)\n  end"), note),
  "mail_name" => wrong.(notes.("  self.mailer_name = \"givens\"\n  def show = mail"), "NotesMailer.show.message.to_s"),
  "mail_controller_path" => wrong.(notes.("  def self.mailer_name = \"givens\"\n  def show = mail"), "NotesMailer.show.message.to_s"),
  "mail_block" => wrong.(notes.("  def note = mail { |format| format.html { render([\"givens\", \"show\"].join(\"/\")) } }"), note),
  "mail_default" => wrong.(notes.("  default template_path: \"givens\"\n  def note = mail(template_name: \"show\")"), note),
  "assigns_defined" => wrong.(base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  define_method(:view_assigns) { { \"given\" => nil } }\n  def show = @given = 7\nend\n"), ask.("Givens")),
  "assigns_made" => wrong.(base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  before_action { define_singleton_method(:view_assigns) { {} } }\n  def show = @given = 7\nend\n"), ask.("Givens")),
  "assigns_concern" => wrong.(base.merge("app/controllers/concerns/fewer.rb" => "module Fewer\n  def view_assigns = super.except(\"given\")\nend\n", "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  include Fewer\n  def show = @given = 7\nend\n"), ask.("Givens")),
  "assigns_struct" => wrong.(base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  delegate :view_assigns, to: :nobody\n  def nobody = Struct.new(:view_assigns).new({})\n  def show = @given = 7\nend\n"), ask.("Givens")),
  "assigns_protected" => wrong.(base.merge("app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\n  private def _protected_ivars = super + [:@given]\nend\n"), ask.("Givens"))
}

seven = "\"seven\""
query = lambda do |set_up, more = {}, run: "", go: "Order.all.first", target: "Asking#one"|
  [{ "app/services/asking.rb" => "class Asking\n  def one = Order.all.first\n  def some = Order.where(id: 1).to_a\n  def has(customer) = customer.orders.to_a\n  def number = Order.count\n  def plucked = Order.pluck(:id)\nend\n", "config/initializers/queries.rb" => "module Firsts\n  def first(*) = \"seven\"\nend\n#{set_up}" }.merge(more),
   "#{run}$given = #{go}", seven, target]
end
later = { "app/models/loosen.rb" => "class Loosen\n  def self.go = LINE\nend\n" }
queries = {
  "query_right" => query.("").then { |files, _, _, target| [files, "$given = Asking.new.one", "nil", target] },
  "query_late" => query.("", later.transform_values { _1.sub("LINE", "ActiveRecord::Relation.prepend(Firsts)") }, run: "Loosen.go; ", go: "Asking.new.one"),
  "query_late_model" => query.("", later.transform_values { _1.sub("LINE", "Order.const_get(:ActiveRecord_Relation).prepend(Firsts)") }, run: "Loosen.go; ", go: "Asking.new.one"),
  "query_production" => query.("ActiveRecord::Relation.prepend(Firsts) if Rails.env.production?\n", run: "ActiveRecord::Relation.prepend(Firsts); ", go: "Asking.new.one"),
  "query_opened" => query.("ActiveSupport.on_load(:active_record) { ActiveRecord::FinderMethods.module_eval { def first(*) = \"seven\" } }\n", go: "Asking.new.one"),
  "query_private" => query.("ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.class_eval { private def exec_queries(*) = @records = [\"seven\"].freeze } }\n", go: "Asking.new.some.first", target: "Asking#some"),
  "query_instantiate" => query.("module Sevens\n  def instantiate_instance_of(*) = \"seven\"\nend\nRails.application.config.to_prepare { Order.extend(Sevens) }\n", run: "Order.insert({ customer_id: 1, id: 1, placed_at: Time.now }); ", go: "Asking.new.some.first", target: "Asking#some"),
  "query_collection" => query.("ActiveSupport.on_load(:active_record) { ActiveRecord::Associations::CollectionAssociation.prepend(Module.new { def load_target = [\"seven\"] }) }\n", go: "Asking.new.has(Customer.create!(name: \"a\", email: \"b@example.com\")).first", target: "Asking#has"),
  "query_reader" => query.("module Readers\n  def orders = [\"seven\"]\nend\nRails.application.config.to_prepare { Customer.prepend(Readers) }\n", go: "Asking.new.has(Customer.new).first", target: "Asking#has"),
  "query_calculations" => query.("ActiveSupport.on_load(:active_record) { ActiveRecord::Calculations.prepend(Module.new { def execute_simple_calculation(*) = \"seven\" }) }\n", go: "Asking.new.number", target: "Asking#number"),
  "query_connection" => query.("ActiveSupport.on_load(:active_record) { ActiveRecord::Result.prepend(Module.new { def cast_values(*) = [\"seven\"] }) }\n", go: "Asking.new.plucked.first", target: "Asking#plucked")
}
FORMS = { **callbacks, **pages, **queries }.freeze
form = ENV.fetch("ONLY", "cb_right")
if form == "callbacks"
  callbacks.delete("cb_sent")
  SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => callbacks.values.map(&:first).reduce({}, :merge) }.freeze
  CASES = callbacks.map { |name, (_, go, value, target)| [name, go, value, target] }.freeze
else
  files, go, value, target = FORMS.fetch(form)
  SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files }.freeze
  CASES = [[form, go, value, target]].freeze
end
