# frozen_string_literal: true

# A concern's callback writes `@given`, and a page reads it (rule 3), and a concern's method that a model's
# own method stands in front of (rule 4). Each form is a way for the page to see another value than the
# callback's 7. One form a shop (ONLY).
LOADS = "module Loads\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :load_given\n  end\n\n  def load_given = @given = 7\nend\n"
MAYBE = LOADS.sub("@given = 7", "(@given = 7 if params[:id])")
READ = "<%= given_of(@given) %>\n"
base = {
  "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
  "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
  "app/controllers/concerns/loads.rb" => LOADS,
  "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  include Loads\n\n  def show = nil\nend\n",
  "app/views/givens/show.html.erb" => READ
}
with = ->(text, more = {}) { base.merge({ "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n#{text}end\n" }, more) }
go = ->(env = "/", action = "show") { "GivensController.action(:#{action}).call(Rack::MockRequest.env_for(\"#{env}\"))[2].each { }" }
loads = ->(text) { { "app/controllers/concerns/loads.rb" => text } }
seven = "\"seven\""
FORMS = {
  "cb_right" => [base, go.(), "7"],
  "cb_maybe" => [base.merge(loads.(MAYBE)), go.(), "nil"],
  "cb_skip" => [with.("  include Loads\n  skip_before_action :load_given\n\n  def show = nil\n"), go.(), "nil"],
  "cb_skip_only" => [with.("  include Loads\n  skip_before_action :load_given, only: %i[show]\n\n  def show = nil\n"), go.(), "nil"],
  "cb_skip_computed" => [with.("  include Loads\n  skip_before_action(*%w[load given].join(\"_\").to_sym)\n\n  def show = nil\n"), go.(), "nil"],
  "cb_skip_if" => [with.("  include Loads\n  skip_before_action :load_given, if: -> { params[:no] }\n\n  def show = nil\n"), go.("/?no=1"), "nil"],
  "cb_skip_reset" => [with.("  include Loads\n  reset_callbacks(:process_action)\n\n  def show = nil\n"), go.(), "nil"],
  "cb_skip_later" => [base.merge("config/initializers/skips.rb" => "Rails.application.config.to_prepare { GivensController.skip_before_action(:load_given) }\n"), go.(), "nil"],
  "cb_halt_first" => [with.("  prepend_before_action { render :show if params[:no] }\n  include Loads\n\n  def show = nil\n"), go.("/?no=1"), "nil"],
  "cb_halt_prepended" => [with.("  include Loads\n  prepend_before_action { render :show if params[:no] }\n\n  def show = nil\n"), go.("/?no=1"), "nil"],
  "cb_halt_rescue" => [with.("  prepend_before_action { raise ArgumentError if params[:no] }\n  include Loads\n  rescue_from(ArgumentError) { render :show }\n\n  def show = nil\n"), go.("/?no=1"), "nil"],
  "cb_raises_first" => [with.("  include Loads\n  rescue_from(ZeroDivisionError) { render :show }\n\n  def show = nil\n", loads.(LOADS.sub("def load_given = @given = 7", "def load_given\n    1 / params[:by].to_i\n    @given = 7\n  end"))), go.("/?by=0"), "nil"],
  "cb_overridden" => [with.("  include Loads\n\n  def show = nil\n  def load_given = @given = \"seven\"\n"), go.(), seven],
  "cb_overridden_empty" => [with.("  include Loads\n\n  def show = nil\n  def load_given = nil\n"), go.(), "nil"],
  "cb_overridden_defined" => [with.("  include Loads\n\n  def show = nil\n  define_method(:load_given) { @given = \"seven\" }\n"), go.(), seven],
  "cb_overridden_prepend" => [with.("  include Loads\n  prepend(Module.new { def load_given = nil })\n\n  def show = nil\n"), go.(), "nil"],
  "cb_overridden_module" => [with.("  include Loads\n  include Others\n\n  def show = nil\n", "app/controllers/concerns/others.rb" => "module Others\n  def load_given = @given = \"seven\"\nend\n"), go.(), seven],
  "cb_overridden_below" => [base.merge("app/controllers/lows_controller.rb" => "class LowsController < GivensController\n  def load_given = nil\nend\n"), "LowsController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }", "nil"],
  "cb_undone" => [with.("  include Loads\n  before_action { remove_instance_variable(:@given) if params[:no] }\n\n  def show = nil\n"), go.("/?no=1"), "nil"],
  "cb_undone_action" => [with.("  include Loads\n\n  def show = (@given = nil if params[:no])\n"), go.("/?no=1"), "nil"],
  "cb_undone_each" => [with.("  include Loads\n\n  def show = instance_variables.grep(/given/).each { instance_variable_set(_1, nil) }\n"), go.(), "nil"],
  "cb_only_words" => [with.("  include Loads\n\n  def show = nil\n", loads.(LOADS.sub("before_action :load_given", "before_action :load_given, only: %w[index].map(&:to_sym)"))), go.(), "nil"],
  "cb_except" => [with.("  include Loads\n\n  def show = nil\n", loads.(LOADS.sub("before_action :load_given", "before_action :load_given, except: :show"))), go.(), "nil"],
  "cb_unless_method" => [with.("  include Loads\n\n  def show = nil\n  def quiet? = params.key?(:no)\n", loads.(LOADS.sub("before_action :load_given", "before_action :load_given, unless: :quiet?"))), go.("/?no=1"), "nil"],
  "cb_in_class_method" => [with.("  include Loads\n\n  def show = nil\n", loads.("module Loads\n  extend ActiveSupport::Concern\n\n  class_methods do\n    def loads_given = before_action(:load_given)\n  end\n\n  def load_given = @given = 7\nend\n")), go.(), "nil"],
  "cb_after" => [with.("  include Loads\n\n  def show = nil\n", loads.(LOADS.sub("before_action", "after_action"))), go.(), "nil"],
  "cb_around" => [with.("  include Loads\n\n  def show = nil\n", loads.(LOADS.sub("before_action", "around_action").sub("def load_given = @given = 7", "def load_given\n    yield\n    @given = 7\n  end"))), go.(), "nil"],
  "cb_with" => [with.("  include Loads\n  before_action(-> { @given = \"seven\" }, if: -> { params[:no] })\n\n  def show = nil\n"), go.("/?no=1"), seven],
  "cb_hook" => [with.("  include Loads\n\n  def show = nil\n", "config/initializers/skips.rb" => "ActiveSupport.on_load(:action_controller_base) { before_action { @given = \"seven\" } }\n", "app/controllers/concerns/loads.rb" => LOADS.sub("@given = 7", "@given ||= 7")), go.(), seven],
  "cb_other_action" => [with.("  include Loads\n\n  def index = render(:show)\n  def show = nil\n", loads.(LOADS.sub("before_action :load_given", "before_action :load_given, only: :show"))), go.("/", "index"), "nil"],
  "cb_live" => [with.("  include Loads\n\n  def show\n    dup.then { |one| one.remove_instance_variable(:@given) }\n    remove_instance_variable([\"@giv\", \"en\"].join)\n  end\n"), go.(), "nil"]
}.freeze
form = ENV.fetch("ONLY", "cb_right")
files, go, value = FORMS.fetch(form)
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => files }.freeze
CASES = [[form, "$given = :unset; #{go}; $given", value, "GivenHelper#given_of"]].freeze
