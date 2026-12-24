# frozen_string_literal: true

# Which reads of params[:key] the reach holds, on made-up controllers: a
# read in an action, in a filter, in a helper method, behind a self call,
# and the ways a read stays wide.

require "minitest/autorun"
require_relative "route_reach"

class RouteReachTest < Minitest::Test
  PARCELS = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :load_parcel, only: [:show, :edit]

      def index
        @parcels = params[:page]
      end

      def show
        @code = params[:id]
        stamp
      end

      def edit = nil

      private

      def load_parcel
        @parcel = params[:id]
      end

      def stamp
        params[:stamp_id]
      end
    end
  RUBY

  APPLICATION = <<~RUBY
    class ApplicationController < ActionController::Base
      helper_method :current_depot

      def current_depot
        params[:depot_id]
      end
    end
  RUBY

  def route(action, *required, klass: "ParcelsController") = { "class" => klass, "action" => action, "required" => required.sort }

  ROUTES = [["index"], ["show", "id", "stamp_id"], ["edit", "id"]].freeze

  def observed(routes: ROUTES.map { route(*_1) }, classes: nil, hooks: {}, **more)
    classes ||= {
      "ParcelsController" => { "ancestors" => %w[ParcelsController ApplicationController], "modules" => [], "wrapper" => nil }
    }
    { "routes" => routes, "dynamic" => false, "blocks" => 0, "classes" => classes, "hooks" => hooks }.merge(more.transform_keys(&:to_s))
  end

  VIEWS = { "names" => [], "dynamic" => false }.freeze

  def reads(files = { "app/controllers/parcels_controller.rb" => PARCELS,
    "app/controllers/application_controller.rb" => APPLICATION }, seen: observed, views: VIEWS)
    summary = Contracts::RouteReach.summary(files)
    Contracts::RouteReach.held(summary, seen, views).transform_values { |list| list.to_h { [[_1["method"], _1["key"]], _1["reason"]] } }
  end

  def test_an_action_and_a_filter_hold_where_every_route_they_run_on_gives_the_key
    held = reads.fetch("ParcelsController")
    assert_nil held.fetch(%w[show id])
    assert_nil held.fetch(%w[load_parcel id])
    assert_equal "ParcelsController#index has a route with no :page segment", held.fetch(%w[index page])
  end

  def test_a_method_that_a_view_may_run_holds_nothing
    why = "a view may run %s, and a view can be rendered with no request"
    routes = [["index", "page", "id", "stamp_id"], ["show", "id", "stamp_id"], ["edit", "id", "stamp_id"]].map { route(*_1) }
    one = { "ancestors" => %w[ParcelsController ApplicationController], "modules" => ["Laid"], "wrapper" => nil }
    held = reads(seen: observed(routes:, classes: { "ParcelsController" => one.merge("modules" => [], "helpers" => ["show"]) })).fetch("ParcelsController")
    assert_equal format(why, "show"), held.fetch(%w[show id])
    assert_equal format(why, "stamp"), held.fetch(%w[stamp stamp_id])
    assert_nil held.fetch(%w[load_parcel id])
    held = reads(seen: observed(routes:, hooks: { "ParcelsController" => ["stamp"] })).fetch("ParcelsController")
    assert_equal format(why, "stamp"), held.fetch(%w[stamp stamp_id])
    held = reads(seen: observed(routes:), views: VIEWS.merge("names" => ["stamp"])).fetch("ParcelsController")
    assert_equal format(why, "stamp"), held.fetch(%w[stamp stamp_id])
    own = "app/controllers/parcels_controller.rb"
    held = reads({ own => PARCELS.sub("before_action", "layout :stamp
    before_action") }, seen: observed(routes:)).fetch("ParcelsController")
    assert_equal format(why, "stamp"), held.fetch(%w[stamp stamp_id])
    laid = "module Laid
    included do
      layout -> { stamp }
    end
  end
  "
    held = reads({ own => PARCELS, "app/controllers/concerns/laid.rb" => laid }, seen: observed(routes:, classes: { "ParcelsController" => one })).fetch("ParcelsController")
    assert_equal format(why, "stamp"), held.fetch(%w[stamp stamp_id])
  end

  def test_a_self_call_reaches_the_method_it_names
    assert_nil reads.fetch("ParcelsController").fetch(%w[stamp stamp_id])
  end

  def test_a_filter_with_no_only_runs_on_every_action
    held = reads({ "app/controllers/parcels_controller.rb" => PARCELS.sub(", only: [:show, :edit]", "") })
    assert_equal "ParcelsController#index has a route with no :id segment", held.fetch("ParcelsController").fetch(%w[load_parcel id])
  end

  def test_a_helper_method_runs_on_every_action_of_each_class_below
    held = reads(seen: observed(routes: ROUTES.map { route(*_1) } + [route("show", "depot_id", "id")]))
    assert_equal "ParcelsController#edit has a route with no :depot_id segment", held.fetch("ApplicationController").fetch(%w[current_depot depot_id])
  end

  def test_a_method_no_route_reaches_stays_wide
    held = reads(seen: observed(routes: [route("index")]))
    assert_equal "no route reaches show", held.fetch("ParcelsController").fetch(%w[show id])
  end

  def test_a_symbol_that_names_a_template_runs_no_method
    rendered = PARCELS.sub("def edit = nil", "def edit = render(:show, status: :ok)")
    assert_nil reads({ "app/controllers/parcels_controller.rb" => rendered }).fetch("ParcelsController").fetch(%w[show id])
    keyed = PARCELS.sub("def edit = nil", "def edit = [params[:show], { show: 1 }]")
    assert_nil reads({ "app/controllers/parcels_controller.rb" => keyed }).fetch("ParcelsController").fetch(%w[show id])
    called = PARCELS.sub("def edit = nil", "def edit = render(json: method(:stamp).call)")
    held = reads({ "app/controllers/parcels_controller.rb" => called }).fetch("ParcelsController")
    assert_equal "ParcelsController#edit has a route with no :stamp_id segment", held.fetch(%w[stamp stamp_id])
  end

  def test_a_hook_runs_on_every_action
    seen = observed(hooks: { "ParcelsController" => ["stamp"] })
    assert_equal "ParcelsController#edit has a route with no :stamp_id segment",
      reads(seen:).fetch("ParcelsController").fetch(%w[stamp stamp_id])
  end

  def test_a_name_a_view_calls_on_its_controller_runs_on_every_action
    views = { "names" => ["stamp"], "dynamic" => false }
    refute_nil reads(views:).fetch("ParcelsController").fetch(%w[stamp stamp_id])
  end

  def test_a_write_of_params_keeps_every_read_of_the_key_wide
    written = PARCELS.sub("def edit = nil", "def edit = params[:id] = 'x'")
    held = reads({ "app/controllers/parcels_controller.rb" => written }).fetch("ParcelsController")
    assert_equal "ParcelsController writes params", held.fetch(%w[show id])
    assert_nil held.fetch(%w[stamp stamp_id])
  end

  def test_a_way_to_the_parameters_off_the_list_is_a_write_of_every_key
    [
      "kept = params; kept[:id] = 1", "params.permit![:id] = 1", "params.presence", "use(params)",
      "pp = request.path_parameters", "request.path_parameters.to_h",
      'request.env["action_dispatch.request.path_parameters"][:id] = 1', "request.env",
      'request.headers["action_dispatch.request.path_parameters"]', 'request.set_header("action_dispatch.request.parameters", {})',
      "use(request)", "copy = request"
    ].each do |shape|
      written = PARCELS.sub("def edit = nil", "def edit\n  #{shape}\nend")
      held = reads({ "app/controllers/parcels_controller.rb" => written }).fetch("ParcelsController")
      assert_equal "ParcelsController writes params", held.fetch(%w[show id]), shape
    end
  end

  def test_a_read_on_the_list_writes_nothing
    [
      "params.require(:parcel).permit(:note)", "params.fetch(:page, 1)", "params.to_unsafe_h", "params.key?(:id)",
      "request.path_parameters[:id]", 'request.env["HTTP_ACCEPT"]', 'request.headers["X-Depot"]',
      'request.get_header("HTTP_ACCEPT")', "request.remote_ip",
      "log(query: request.query_parameters, body: request.request_parameters)"
    ].each do |shape|
      quiet = PARCELS.sub("def edit = nil", "def edit\n  #{shape}\nend")
      held = reads({ "app/controllers/parcels_controller.rb" => quiet }).fetch("ParcelsController")
      assert_nil held.fetch(%w[show id]), shape
    end
  end

  def test_code_that_runs_an_action_outside_the_router_keeps_every_read_wide
    files = { "app/controllers/parcels_controller.rb" => PARCELS }
    summary = Contracts::RouteReach.summary(files)
    ["ParcelsController.action(:show).call(env)", "Admin::ParcelsController.dispatch(:show, req, res)",
     "ParcelsController.new.process(:show)"].each do |shape|
      assert Contracts::RouteReach.runs_actions?({ "lib/relay.rb" => shape }), shape
    end
    refute Contracts::RouteReach.runs_actions?({ "lib/relay.rb" => "job.dispatch(:show); Mailer.process(:x)" })
    held = Contracts::RouteReach.held(summary, observed, VIEWS, direct: true).fetch("ParcelsController")
    assert_equal "the application's code runs an action outside the router", held.find { _1["method"] == "show" }.fetch("reason")
  end

  def test_a_filter_that_is_handed_the_controller_writes_its_params
    ["before_action { |c| c.params[:id] = 1 }", "before_action { |c| c.params = { id: 1 } }", "before_action { |c| c.params.merge!(id: 1) }",
     "before_action { |c| given = c.params }", "before_action { |c| c.request.path_parameters[:id] = 1 }", "before_action { |c| c&.params[:id] ||= 1 }",
     "before_action { itself.params[:id] = 1 }", "before_action { @_params[:id] = 1 }", "before_action { |c| c.send(:params=, { id: 1 }) }"].each do |shape|
      changed = PARCELS.sub("  before_action :load_parcel", "  #{shape}\n  before_action :load_parcel")
      held = reads({ "app/controllers/parcels_controller.rb" => changed }).fetch("ParcelsController")
      assert_equal "ParcelsController writes params", held.fetch(%w[show id]), shape
    end
    quiet = PARCELS.sub("  before_action :load_parcel", "  before_action { |c| log(c.params[:id], c.request.remote_ip) }\n  before_action :load_parcel")
    assert_nil reads({ "app/controllers/parcels_controller.rb" => quiet }).fetch("ParcelsController").fetch(%w[show id])
  end

  def test_code_that_changes_the_parameters_of_an_object_it_was_handed_keeps_every_read_wide
    ["@controller.params[:id] = 1", "@controller.params.delete(:id)", "@controller.params = {}", "@controller.params ||= {}", "given = @controller.params",
     "@controller.request.path_parameters[:id] = 1", "use(@controller.request)", "@controller.request.set_header(\"action_dispatch.request.parameters\", {})",
     "@controller.public_send(:params)", "@controller.public_send(:\"par\x61ms=\", {})"].each do |shape|
      assert Contracts::RouteReach.changes_handed?({ "app/services/preparer.rb" => "class Preparer\n  def run = (#{shape})\nend\n" }), shape
    end
    ["params[:id] = 1", "use(params)", "request.path_parameters[:id] = 1", "@controller.params[:id]", "@controller.request.remote_ip",
     "Current.request = request", "@controller.request.params[:id]", "Settings.params[:id] = 1"].each do |shape|
      refute Contracts::RouteReach.changes_handed?({ "app/services/preparer.rb" => "class Preparer\n  def run = (#{shape})\nend\n" }), shape
    end
    summary = Contracts::RouteReach.summary({ "app/controllers/parcels_controller.rb" => PARCELS })
    held = Contracts::RouteReach.held(summary, observed, VIEWS, handed: true).fetch("ParcelsController")
    assert_equal "the application's code may change the parameters of an object it was handed", held.find { _1["method"] == "show" }.fetch("reason")
  end

  def test_a_view_that_changes_params_keeps_every_read_wide
    ["<% params[:id] = 1 %>", "<% params[:id] ||= 1 %>", "<% controller.params[:id] = 1 %>", "<% params.delete(:id) %>", "<% params.merge!(id: 1) %>",
     "<% kept = params; kept[:id] = 1 %>", "<% params.tap { |kept| kept[:id] = 1 } %>", "<% params[[:id][0]] = 1 %>", "<% use(params) %>",
     "<% request.parameters[:id] = 1 %>"].each do |text|
      views = Contracts::RouteReach.controller_calls({ "app/views/parcels/show.html.erb" => text })
      assert_equal "a view or a helper changes params", reads(views:).fetch("ParcelsController").fetch(%w[show id]), text
    end
    ["<% if params[:id] == \"1\" %><% end %>", "<% params[:id] =~ /a/ %>", "<%= params.merge(id: 1) %>", "<%= link_to params[:id] %>",
     "<%= form_with(url: x) do |f| %><%= f.text params[:id] %><% end %>", "<%= yield params[:id] %>", "<%# params[:id] = 1 %>", "<p>request params = 1</p>", "<%% params %>",
     "<% if request.path == params[:to] -%>a<%- else %>b<% end %>"].each do |text|
      refute Contracts::RouteReach.controller_calls({ "app/views/parcels/show.html.erb" => text }).fetch("writes"), text
    end
  end

  def test_a_helper_and_a_template_of_another_handler_are_held_to_the_same_reads
    writes = ->(path, text) { Contracts::RouteReach.view_writes?(path, text) }
    ["kept = params\n    kept[:id] = 1", "request.parameters[:id] = 1", "controller.params[:id] = 1", "send(:params)"].each do |body|
      assert writes.("app/helpers/parcels_helper.rb", "module ParcelsHelper\n  def step\n    #{body}\n  end\nend\n"), body
    end
    refute writes.("app/helpers/parcels_helper.rb", "module ParcelsHelper\n  def step = params[:step] || request.path\nend\n")
    assert writes.("app/views/parcels/show.json.jbuilder", "json.id(params.tap { _1[:id] = 1 })")
    refute writes.("app/views/parcels/show.json.jbuilder", "json.id params[:id]")
    assert writes.("app/views/parcels/show.html.haml", "%p= params[:id]"), "no reader of this handler"
    refute writes.("app/views/parcels/show.html.haml", "%p= parcel.id")
  end

  def test_a_template_in_a_render_counts_as_a_view
    inline = ->(call) { Contracts::RouteReach.inline_writes?("class ParcelsController\n  def show = #{call}\nend\n", senders: ["ParcelsController"]) }
    write = '"<% params[:id] = 1 %>"'
    ["render(inline: #{write})", "render_to_string(inline: body)", "{ inline: #{write} }", "{ \"inline\" => #{write} }", "render(**options, inline: #{write})",
     "send(:render, inline: #{write})", "render_to_body(inline: #{write})", "[:inline].each { render(_1 => #{write}) }", 'render(inline: "params[:id] = 1; xml.ok", type: :builder)',
     'render(inline: "<%= 1 %>", type: kind)', 'render(inline: "<%= 1 %>", **options)', 'render("in\x6cine": body)',
     'render(inline: "<%= render(inline: params.delete(:id)) %>")'].each { assert inline.(_1), _1 }
    # The handler that reads the text can change, so no text is trusted. A
    # key may leave a hash that spells it beside `disposition`.
    ['render(inline: "<%= params[:id] %>")', "render_to_string({ disposition: :inline }.fetch(:disposition) => body)", 'other.send_data(file, disposition: "inline")',
     'send_data(file, { disposition: "inline" })', 'store(file, disposition: "inline")', 'other.instance_eval { send_data(file, disposition: "inline") }',
     'send_file(render(inline: body), disposition: "inline")'].each { assert inline.(_1), _1 }
    ['send_data(file, disposition: "inline")', "send_file path, type: \"image/png\", disposition: :inline", "inline(params[:id])"].each { refute inline.(_1), _1 }
    assert Contracts::RouteReach.inline_writes?("class Store\n  def show = send_file(path, disposition: :inline)\nend\n", senders: ["ParcelsController"])
    ["def send_file(path, **options) = render(options)", "define_method(:send_data) { }", 'alias_method "send_file", :keep'].each { assert Contracts::RouteReach.redefines_sending?(_1), _1 }
    refute Contracts::RouteReach.redefines_sending?("send_file(path, disposition: :inline)")
    assert Contracts::RouteReach.view_writes?("app/views/parcels/show.html.erb", "<%= render inline: body %>")
  end

  def test_a_send_with_a_name_the_text_does_not_give_keeps_the_reads_wide
    sent = PARCELS.sub("def edit = nil", "def edit = send(params[:step])")
    held = reads({ "app/controllers/parcels_controller.rb" => sent }).fetch("ParcelsController")
    assert_equal "ParcelsController calls a method by a name its text does not give", held.fetch(%w[show id])
  end

  def test_a_wrapper_key_stays_wide
    classes = { "ParcelsController" => { "ancestors" => %w[ParcelsController], "modules" => [], "wrapper" => "id" } }
    assert_equal "ParcelsController wraps the parameters in :id", reads(seen: observed(classes:)).fetch("ParcelsController").fetch(%w[show id])
  end

  def test_a_module_the_contract_does_not_read_keeps_the_reads_wide
    classes = { "ParcelsController" => { "ancestors" => %w[ParcelsController], "modules" => ["Tracking"], "wrapper" => nil } }
    assert_equal "ParcelsController includes Tracking, which the contract does not read",
      reads(seen: observed(classes:)).fetch("ParcelsController").fetch(%w[show id])
  end

  def test_a_module_that_is_read_names_its_calls_for_every_action
    tracking = "module Tracking\n  extend ActiveSupport::Concern\n  included { before_action :stamp }\nend\n"
    classes = { "ParcelsController" => { "ancestors" => %w[ParcelsController], "modules" => ["Tracking"], "wrapper" => nil } }
    held = reads({ "app/controllers/parcels_controller.rb" => PARCELS, "app/controllers/concerns/tracking.rb" => tracking },
      seen: observed(classes:)).fetch("ParcelsController")
    assert_equal "ParcelsController#edit has a route with no :stamp_id segment", held.fetch(%w[stamp stamp_id])
    assert_nil held.fetch(%w[show id])
  end

  def test_a_route_that_takes_its_controller_from_the_path_keeps_every_read_wide
    assert_equal "a route takes its controller or its action from the path",
      reads(seen: observed(dynamic: true)).fetch("ParcelsController").fetch(%w[show id])
  end

  def test_a_gem_controller_below_the_application_runs_its_filters_and_helpers
    classes = observed["classes"].merge("Depot::SessionsController" => { "ancestors" => %w[ApplicationController], "modules" => [], "wrapper" => nil })
    routes = ROUTES.map { route(*_1) } + [route("new", klass: "Depot::SessionsController")] + [route("index", "depot_id")]
    held = reads(seen: observed(routes:, classes:)).fetch("ApplicationController")
    assert_equal "Depot::SessionsController#new has a route with no :depot_id segment", held.fetch(%w[current_depot depot_id])
  end

  def test_a_key_is_typed_on_a_class_only_where_each_class_that_keeps_its_params_holds_it
    held = { "ApplicationController" => [{ "key" => "id", "reason" => nil }],
             "ParcelsController" => [{ "key" => "id", "reason" => "ParcelsController#index has a route with no :id segment" }],
             "DepotsController" => [{ "key" => "id", "reason" => nil }, { "key" => "code", "reason" => nil }] }
    parents = { "ApplicationController" => "ActionController::Base", "ParcelsController" => "ApplicationController",
                "DepotsController" => "ApplicationController" }
    typed = Contracts::RouteReach.typed(held, parents, parents.keys)
    # The parcels' read of :id keeps the application's params from typing
    # it; the depots type their own keys.
    assert_equal({ "DepotsController" => %w[code id] }, typed)
    assert_equal "DepotsController", Contracts::RouteReach.holder("DepotsController", typed, parents)
    assert_nil Contracts::RouteReach.holder("ParcelsController", typed, parents)
  end
end
