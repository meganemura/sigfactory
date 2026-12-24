# frozen_string_literal: true

# Forms asked of the rule in the code (head bc363a221): what the app holds, and the
# request that hands Kept another value than a request can hold.
KEPT = "class Kept\n  class << self\n    attr_accessor :seen\n  end\n  def initialize(item) = @item = item\n  def told = (Kept.seen = @item.class.name).to_s\nend\n"
SHOW = "  def show\n    Kept.new(params[:item]).told\n    render plain: \"x\"\n  end\n"
ROUTES = "Rails.application.routes.draw do\n  get \"crates\", to: \"crates#show\"\nend\n"
BASE = { "app/models/kept.rb" => KEPT, "config/routes.rb" => ROUTES, "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n#{SHOW}end\n" }.freeze
def crates(more, show = SHOW, above = "ActionController::Base") = { "app/controllers/crates_controller.rb" => "class CratesController < #{above}\n#{more}#{show}end\n" }
def routes(lines) = { "config/routes.rb" => "Rails.application.routes.draw do\n#{lines}end\n" }
def middle(line, use = "Stamp") = { "lib/stamp.rb" => "class Stamp\n  def initialize(app) = @app = app\n  def call(env)\n    #{line}\n    @app.call(env)\n  end\nend\n", "config/initializers/stamp.rb" => "require Rails.root.join(\"lib/stamp\").to_s\nRails.application.config.middleware.use #{use}\n" }
OTHER_DESK = ->(body) { { "app/models/order_desk.rb" => body, "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show\n    OrderDesk.new(params.permit(:item).merge(item: Date.current)).go\n    render plain: \"x\"\n  end\nend\n" } }

GET = 's.get "/crates?item=a"'
CODE = {
  "v0" => [{}, GET],
  "v0_controller_test" => [{ "test/controllers/crates_controller_test.rb" => "require \"test_helper\"\nclass CratesControllerTest < ActionController::TestCase\n  test \"shows\" do\n    get :show, params: { item: 1 }\n  end\nend\n" }, GET],
  "v_gem" => [crates("  before_action { param! :item, Date }\n"), 's.get "/crates?item=2026-01-02"'],
  "v_route_extra" => [routes("  get \"crates\", to: \"crates#show\", item: :big\n"), 's.get "/crates"'],
  "v_route_production" => [routes("  get \"crates\", to: \"crates#show\"\n  get \"big\", to: \"crates#show\", item: :big if Rails.env.production?\n"), 's.get "/big"'],
  "v_route_feature" => [routes("  get \"crates\", to: \"crates#show\"\n  scope(item: ENV[\"BIG\"] ? 1..2 : \"small\") { get \"big\", to: \"crates#show\" }\n"), 's.get "/big"'],
  "v_exceptions_app" => [crates("  before_action { request.query_parameters[:item] = Date.current; raise ActiveRecord::RecordNotFound if request.path == \"/crates\" }\n").merge(routes("  get \"crates\", to: \"crates#show\"\n  match \"404\", to: \"lost#show\", via: :all\n"), "app/controllers/lost_controller.rb" => "class LostController < ActionController::Base\n#{SHOW}end\n", "config/initializers/lost.rb" => "Rails.application.config.exceptions_app = Rails.application.routes\nRails.application.config.action_dispatch.show_exceptions = :all\nRails.application.config.consider_all_requests_local = false\n"), GET],
  "v_test_as" => [{ "test/test_helper.rb" => "require \"action_controller/test_case\"\n", "test/controllers/crates_controller_test.rb" => "require \"test_helper\"\nclass CratesControllerTest < ActionController::TestCase\n  test \"shows\" do\n    post :show, params: { item: Date.current }, as: :html\n  end\nend\n" }, :test],
  "v_reader" => [OTHER_DESK.call("class OrderDesk\n  attr_reader :params\n  def initialize(params) = @params = params\n  def go = Kept.new(params[:item]).told\nend\n"), GET],
  "v_struct" => [OTHER_DESK.call("OrderDesk = Struct.new(:params) do\n  def go = Kept.new(params[:item]).told\nend\n"), GET],
  "v_reader_percent" => [OTHER_DESK.call("class OrderDesk\n  attr_reader(*%w[params])\n  def initialize(given) = @params = given\n  def go = Kept.new(params[:item]).told\nend\n"), GET],
  "v_reader_computed" => [OTHER_DESK.call("class OrderDesk\n  [\"par\" + \"ams\"].each { |name| attr_reader name }\n  def initialize(given) = @params = given\n  def go = Kept.new(params[:item]).told\nend\n"), GET],
  "v_instance_eval" => [crates("", "  def show\n    OpenStruct.new(params: params.permit(:item).merge(item: Date.current)).instance_eval { Kept.new(params[:item]).told }\n    render plain: \"x\"\n  end\n").merge("config/initializers/open.rb" => "require \"ostruct\"\n"), GET],
  "v_mailer_line" => [{ "app/mailers/note_mailer.rb" => "class NoteMailer < ActionMailer::Base\n  def note = (Kept.new(params[:item]).told if ActionController::Parameters.new(a: 1)[:a])\nend\n", "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show\n    NoteMailer.with(item: Date.current).note.message\n    render plain: \"x\"\n  end\nend\n" }, GET],
  "v_rack_constant" => [middle("Rack::Request.new(env).POST; env[Rack::RACK_REQUEST_FORM_PAIRS] = [[\"item\", Date.current]]").merge(routes("  post \"crates\", to: \"crates#show\"\n")), 's.post "/crates", params: { item: "a" }'],
  "v_send_get" => [middle("%i[GET POST].each { |name| ActionDispatch::Request.new(env).public_send(name)[\"item\"] = Date.current }"), GET],
  "v_send_get_plain" => [middle("ActionDispatch::Request.new(env).public_send(:GET)[\"item\"] = Date.current"), GET],
  "v_header_computed" => [middle("env[%w[action_dispatch request query_parameters].join(\".\")] = { \"item\" => Date.current }"), GET],
  "v_set_header" => [middle("ActionDispatch::Request.new(env).set_header(\"action_dispatch.request.\" + \"query_parameters\", { \"item\" => Date.current })"), GET],
  "v_env_each" => [middle("ActionDispatch::Request.new(env).GET\n    env.each_value { |value| value[\"item\"] = Date.current if value.is_a?(ActiveSupport::HashWithIndifferentAccess) && value.key?(\"item\") }"), GET],
  "v_kept_get" => [middle("held = ActionDispatch::Request.new(env).query_parameters\n    held[\"item\"] = Date.current"), GET],
  "v_vendor" => [{ "vendor/stamp/stamp.rb" => "class Stamp\n  def initialize(app) = @app = app\n  def call(env)\n    ActionDispatch::Request.new(env).GET[\"item\"] = Date.current\n    @app.call(env)\n  end\nend\n", "config/initializers/stamp.rb" => "require Rails.root.join(\"vendor/stamp/stamp\").to_s\nRails.application.config.middleware.use Stamp\n" }, GET],
  "v_to_unsafe" => [crates("  before_action { params.to_unsafe_h; params.each_pair { |key, _| params.send(:[]=, key, Date.current) } }\n"), GET],
  "v_presence" => [crates("", "  def show\n    Kept.new(params[:item].presence).told\n    render plain: \"x\"\n  end\n").merge("lib/kind.rb" => "class String\n  def presence = to_sym\nend\n", "config/initializers/kind.rb" => "require Rails.root.join(\"lib/kind\").to_s\n"), GET],
  "v_later_splat" => [crates("", "  def show\n    KeptBy.new(item: params[:item], **more).told\n    render plain: \"x\"\n  end\n  private def more = { item: Date.current }\n").merge("app/models/kept_by.rb" => "class KeptBy\n  def initialize(item:) = @item = item\n  def told = Kept.seen = @item.class.name\nend\n"), GET, "KeptBy#initialize(item)"]
}.freeze
