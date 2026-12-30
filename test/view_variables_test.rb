# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/view_variables"

# The type of an instance variable a template reads, from the type decided
# for the controllers that render the template, on a made-up parcels
# controller and the shop's mailer: a write before every render gives the
# controller's type, and each render the text does not settle, or one that
# can come before a write, keeps the variable untyped with the reason.
class ViewVariablesTest < Minitest::Test
  include Hegel::Syntax::Methods
  VIEW = "::Sigfactory::Views::ParcelsController"
  LEFT = "so sigfactory leaves it untyped"

  PARCELS = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :find_parcel, only: [:edit]

      def show
        @parcel = Parcel.find(params[:id])
      end

      def index
        @parcels = Parcel.all
      end

      def edit
      end

      def update
        @parcel = Parcel.find(params[:id])
        render :edit
      end

      private

      def find_parcel
        @parcel = Parcel.find(params[:id])
      end
    end
  RUBY

  def place(text, name)
    line = text.lines.index { _1.match?(/def #{name}\b/) } or raise name
    Sigfactory::Facts::Place.new(path: "app/controllers/parcels_controller.rb", line: line + 1)
  end

  def controller(text, actions, callbacks = [Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: ["edit"], except: [], conditional: false)])
    names = text.scan(/def (\w+)/).flatten
    Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions:, callbacks:, defined: names.to_h { [_1, place(text, _1)] })
  end

  def template(path, code, owners: ["::ParcelsController"], rendered_by: nil)
    Sigfactory::Facts::Template.new(default_render: [], path:, handler: "erb", format: "html", owner: owners.first, owners:, rendered_by:, locals: nil, undeclared_locals: nil,
                                    streamed: nil, unrendered: nil, code:, unread: nil)
  end

  def facts(controllers)
    views = ["::ParcelsController", *controllers.map(&:name)].uniq.map { Sigfactory::Facts::View.new(owner: _1, helpers: [], helper_methods: []) }
    Shop.facts.with(controllers: [*Shop.facts.controllers, *controllers], views: [*Shop.facts.views, *views])
  end

  def row(type, owner: "::ParcelsController", name: "@parcel", reason: nil)
    Sigfactory::Results::Variable.new(owner:, name:, type:, reason:)
  end

  def decide(templates, text: PARCELS, actions: %w[show index edit update], rows: [row("::Parcel")], controllers: nil, files: {}, writes: [])
    controllers ||= [controller(text, actions)]
    texts = { "app/controllers/parcels_controller.rb" => text, **files }
    decision = Sigfactory::ViewVariables::Decision.new(texts, facts(controllers), templates)
    decision.variables(rows, writes).to_h do |row|
      early = decision.early[[row.owner, row.name]]
      # A render that may come before the write gives nil beside the type.
      assert_includes row.type, "nil" if early && row.type
      [[row.owner, row.name], early ? [nil, "#{early}, #{LEFT}"] : [row.type, row.reason]]
    end
  end

  def test_a_template_its_action_writes_before_its_end_reads_the_controllers_type
    found = decide([template("app/views/parcels/show.html.erb", "@parcel.weight\n")])

    assert_equal ["::Parcel", nil], found.fetch([VIEW, "@parcel"])
  end

  # A request runs a page with no action of its name only where a route names
  # it, or gives no one name, or other code runs actions by name.
  def test_a_page_with_no_action_has_the_actions_that_render_it_unless_a_request_may_name_it
    text = PARCELS.sub("render :edit", "render :label")
    path = "app/views/parcels/label.html.erb"
    pages = lambda do |action = nil, owner: "::ParcelsController", reason: nil, dispatches: false|
      routes = action ? [Sigfactory::Facts::Route.new(lines: 1, path: nil, line: nil, controller: owner, action:, reason:)] : []
      decision = Sigfactory::ViewVariables::Decision.new({ "app/controllers/parcels_controller.rb" => text }, facts([controller(text, %w[show index edit update])]).with(routes:), [template(path, "@parcel.weight\n")])
      decision.pages(VIEW, "@parcel", dispatches:).fetch(path)&.map { [_1.action, _1.ends] }
    end
    assert_equal [[:update, false]], pages.()
    assert_equal [[:update, false]], pages.("show")
    assert_equal [[:update, false]], pages.("label", owner: "::OrdersController")
    assert_nil pages.("label")
    assert_nil pages.("", reason: "the action is not fixed")
    assert_nil pages.("", owner: "*", reason: "the controller is not fixed")
    assert_nil pages.(dispatches: true)
  end

  # A helper that writes the variable takes the pages of the views whose
  # templates run it, and of no other view.
  def test_a_helper_that_writes_takes_only_the_pages_that_may_run_it
    helper = { "app/helpers/desk_helper.rb" => "module DeskHelper\n  def as_parcel\n    @parcel = nil\n    yield\n  end\n\n  def as_later = as_parcel { 1 }\nend\n" }
    path = "app/views/parcels/show.html.erb"
    desk = "class DeskController < ApplicationController\n  def index = nil\nend\n"
    pages = lambda do |*others, code: "@parcel.weight\n"|
      base = facts([controller(PARCELS, %w[show index edit update]), controller(desk, %w[index], []).with(name: "::DeskController")])
      views = base.views.map { _1.owner == "::ParcelsController" ? _1.with(helpers: ["DeskHelper"]) : _1 }
      decision = Sigfactory::ViewVariables::Decision.new({ "app/controllers/parcels_controller.rb" => PARCELS, "app/controllers/desk_controller.rb" => desk }.merge(helper), base.with(views:, routes: []), [template(path, code), *others])
      decision.pages(VIEW, "@parcel", dispatches: false).key?(path)
    end
    assert pages.()
    assert pages.(template("app/views/desk/index.html.erb", "as_parcel { 1 }\n", owners: ["::DeskController"]))
    refute pages.(code: "as_parcel { 1 }\n@parcel.weight\n")
    refute pages.(code: "as_later\n@parcel.weight\n")
    refute pages.(code: "send(params[:how])\n@parcel.weight\n")
    refute pages.(template("app/views/parcels/_row.html.erb", "as_parcel { 1 }\n"))
    refute pages.(template("app/views/shared/_row.html.erb", "as_parcel { 1 }\n", owners: []))
    # The partial of another folder, which this page renders.
    row = template("app/views/desk/_row.html.erb", "as_parcel { 1 }\n", owners: ["::DeskController"], rendered_by: [path])
    refute pages.(row, code: "render @rows\n@parcel.weight\n")
  end

  # An action of another controller renders a page by its full name.
  def test_a_page_that_another_controller_names_in_full_has_its_actions_too
    path = "app/views/parcels/edit.html.erb"
    pages = lambda do |body, actions: %w[lost], more: {}|
      other = "class LostController < ApplicationController\n  def lost\n    #{body}\n  end\nend\n"
      guest = Sigfactory::Facts::Controller.new(name: "::LostController", actions:, callbacks: [], defined: { "lost" => Sigfactory::Facts::Place.new(path: "app/controllers/lost_controller.rb", line: 2) })
      texts = { "app/controllers/parcels_controller.rb" => PARCELS, "app/controllers/lost_controller.rb" => other, **more }
      Sigfactory::ViewVariables::Decision.new(texts, facts([controller(PARCELS, %w[show index edit update]), guest]), [template(path, "@parcel.weight\n")]).pages(VIEW, "@parcel").fetch(path)&.map { [_1.controller, _1.action, _1.calls.size, _1.ends] }
    end
    own = [["::ParcelsController", :edit, 0, true], ["::ParcelsController", :update, 1, false]]
    assert_equal own, pages.("1")
    assert_equal own, pages.("render :edit")
    ["render \"parcels/edit\"", "render template: \"parcels/edit\""].each { |body| assert_equal [*own, ["::LostController", :lost, 1, false]], pages.(body), body }
    assert_nil pages.("render \"parcels/edit\"", actions: [])
    assert_nil pages.("render params[:page]")
    assert_nil pages.("render \"parcels/edit\"", more: { "app/models/label.rb" => "class Label\n  def print = ApplicationController.render(\"parcels/edit\")\nend\n" })
  end

  # A render of a value may name any partial until its type is known.
  def test_a_partial_has_no_page_of_a_render_whose_records_name_another
    base = Sigfactory::Facts::Controller.new(name: "::ApplicationController", actions: [], callbacks: [], defined: {})
    index = PARCELS.sub("def index\n", "def index\n    @orders = Order.all\n")
    known = facts([controller(index, %w[show index edit update]), base])
    known = known.with(namespaces: [*known.namespaces, known.namespaces.first.with(name: "ApplicationController", superclass: "ActionController::Base", includes: [], prepends: [])])
    pages = lambda do |*rows, more: {}|
      templates = [template("app/views/parcels/_label.html.erb", "@parcel.weight\n", rendered_by: ["app/views/parcels/show.html.erb"]), template("app/views/parcels/show.html.erb", "render \"label\"\n"), template("app/views/parcels/index.html.erb", "render @orders\n")]
      decision = Sigfactory::ViewVariables::Decision.new({ "app/controllers/parcels_controller.rb" => index, **more }, known, templates)
      decision.decided(rows)
      decision.pages(VIEW, "@parcel").fetch("app/views/parcels/_label.html.erb")&.map(&:action)
    end
    orders = row("::Order::ActiveRecord_Relation", name: "@orders")
    assert_equal [:show], pages.(orders)
    # The class above runs the page too, and what writes there may give any.
    ["def load = @orders = [1]", "Object.new.instance_eval { @orders = [1] }"].each { |line| assert_equal %i[index show], pages.(orders, more: { "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  #{line}\nend\n" })&.sort, line }
    assert_equal %i[index show], pages.()&.sort
    assert_equal %i[index show], pages.(row(nil, name: "@orders", reason: "a write by its name may give it"))&.sort
  end

  def test_what_runs_an_action_by_name
    ["ParcelsController.action(:label).call(env)", "controller.process(name)", "dispatch(:label, request, response)", "controller.public_send(:process, name)", "ParcelsController.method(:action)",
     "def method_for_action(name) = \"show\"", "def action_missing(name) = nil", "def process(name, *) = super(\"label\")"].each { |text| assert Sigfactory::ViewVariables.dispatches?(text), text }
    ["form(action: :label)", "def process = 1", "def process(name) = keep(name)", "queue.process", "request.action", "send(:keep, :action)"].each { |text| refute Sigfactory::ViewVariables.dispatches?(text), text }
  end

  # A render that may come early gives nil, and the types of the controllers
  # that may run the page, not of every controller of the app.
  def test_an_early_render_takes_the_types_of_the_controllers_that_may_run_the_page
    text = PARCELS.sub("  def show\n", "  def show\n    return unless params[:id]\n")
    crates = "class CratesController < ApplicationController\n  def index = @parcel = 1\nend\n"
    other = Sigfactory::Facts::Controller.new(name: "::CratesController", actions: %w[index], callbacks: [], defined: {})
    typed = lambda do |crate, *pages|
      decision = Sigfactory::ViewVariables::Decision.new({ "app/controllers/parcels_controller.rb" => text, "app/controllers/crates_controller.rb" => crate },
                                                         facts([controller(text, %w[show index edit update]), other]), pages)
      decision.variables([row("::Parcel"), row("::Integer", owner: "::CratesController")], []).to_h { [_1.owner, _1.type] }.fetch(VIEW)
    end
    page = template("app/views/parcels/show.html.erb", "@parcel.weight\n")

    assert_equal "::Parcel | nil", typed.(crates, page)
    assert_equal "::Integer | ::Parcel | nil", typed.(crates.sub("= @parcel = 1", "= render(\"parcels/show\")"), page)
    assert_equal "::Integer | ::Parcel | nil", typed.(crates.sub("= @parcel = 1", "= render(params[:page])"), page)
    row = template("app/views/parcels/_row.html.erb", "@parcel.weight\n", rendered_by: ["::ParcelsController"])
    assert_equal "::Parcel | nil", typed.(crates, row)
    assert_equal "::Parcel | nil", typed.(crates, row.with(rendered_by: nil))
  end

  # A partial that the facts give no caller for takes the types of the
  # controllers whose code may render it.
  def test_a_partial_with_an_unknown_caller_takes_the_types_of_the_places_that_may_render_it
    crates = "class CratesController < ApplicationController\n  def index = @parcel = 1\nend\n"
    other = Sigfactory::Facts::Controller.new(name: "::CratesController", actions: %w[index], callbacks: [], defined: {})
    row = template("app/views/parcels/_row.html.erb", "@parcel.weight\n")
    typed = lambda do |texts = {}, *pages|
      code = { "app/controllers/parcels_controller.rb" => PARCELS, "app/controllers/crates_controller.rb" => crates }.merge(texts)
      decision = Sigfactory::ViewVariables::Decision.new(code, facts([controller(PARCELS, %w[show index edit update]), other]), [row, *pages])
      decision.variables([row("::Parcel"), row("::Integer", owner: "::CratesController")], []).to_h { [_1.owner, _1.type] }.fetch(VIEW)
    end
    own = "::Parcel | nil"
    both = "::Integer | ::Parcel | nil"
    helper = ->(body) { { "app/helpers/rows_helper.rb" => "module RowsHelper\n  def rows(given = nil) = #{body}\nend\n" } }
    page = ->(folder, code) { template("app/views/#{folder}/index.html.erb", code).with(owner: "::#{folder.capitalize}Controller", owners: ["::#{folder.capitalize}Controller"]) }

    assert_equal own, typed.()
    assert_equal both, typed.({ "app/controllers/crates_controller.rb" => crates.sub("= @parcel = 1", "\n    @parcel = 1\n    render partial: \"parcels/row\"\n  end") })
    assert_equal both, typed.({}, page.("crates", "render(\"parcels/row\")\n"))
    assert_equal own, typed.({}, page.("parcels", "render(\"parcels/row\")\n"))
    # A helper renders it where it is called.
    assert_equal own, typed.(helper.("render(\"parcels/row\")"))
    assert_equal own, typed.(helper.("render(\"parcels/row\")"), page.("parcels", "rows\n"))
    assert_equal both, typed.(helper.("render(\"parcels/row\")"), page.("crates", "rows\n"))
    assert_equal both, typed.(helper.("render(given)"), page.("crates", "rows(@parcel)\n"))
    assert_equal both, typed.(helper.("render(\"parcels/row\")").merge("lib/kept.rb" => "class Kept\n  RUNS = %i[rows].freeze\nend\n"))
    assert_equal both, typed.({ "app/models/kept.rb" => "class Kept\n  def show(view) = view.render(\"parcels/row\")\nend\n" })
  end

  # The facts name the callers that spell the partial. One that gets the name
  # in a value is beside them.
  def test_a_render_that_gets_the_name_in_a_value_counts_beside_the_known_ones
    crates = "class CratesController < ApplicationController\n  def index = @parcel = 1\nend\n"
    other = Sigfactory::Facts::Controller.new(name: "::CratesController", actions: %w[index], callbacks: [], defined: {})
    shown = template("app/views/parcels/show.html.erb", "render(\"row\")\n")
    row = template("app/views/parcels/_row.html.erb", "@parcel.weight\n", rendered_by: ["app/views/parcels/show.html.erb"])
    typed = lambda do |code, texts: {}, rows: []|
      page = template("app/views/crates/index.html.erb", code).with(owner: "::CratesController", owners: ["::CratesController"])
      files = { "app/controllers/parcels_controller.rb" => PARCELS, "app/controllers/crates_controller.rb" => crates }.merge(texts)
      decision = Sigfactory::ViewVariables::Decision.new(files, facts([controller(PARCELS, %w[show index edit update]), other]), [shown, row, page])
      decision.variables([row("::Parcel"), row("::Integer", owner: "::CratesController"), *rows], []).to_h { [_1.owner, _1.type] }.fetch(VIEW)
    end
    named = ->(value) { { "app/controllers/crates_controller.rb" => crates.sub("@parcel = 1", "(@above = #{value}; @parcel = 1)") } }

    assert_equal "::Parcel", typed.("1\n")
    assert_equal "::Integer | ::Parcel", typed.("render(params[:row])\n")
    # A variable that every write gives another name.
    assert_equal "::Integer | ::Parcel", typed.("render(@above)\n")
    # A path that the code spells may be rendered right there, before the write.
    assert_equal "::Integer | ::Parcel | nil", typed.("render(@above)\n", texts: named.('"parcels/row"'))
    assert_equal "::Integer | ::Parcel | nil", typed.("render(@above)\n", texts: named.("{ partial: \"parcels/row\" }"))
    assert_equal "::Integer | ::Parcel", typed.("render(@above)\n", texts: named.("params[:row]"))
    assert_equal "::Parcel", typed.("render(@above)\n", texts: named.('"crates/subnav"'))
    assert_equal "::Parcel", typed.("render(partial: @above)\n", texts: named.("{ partial: \"subnav\", locals: {} }"))
    # A helper that hands its argument on.
    helper = { "app/helpers/rows_helper.rb" => "module RowsHelper\n  def rows(*given) = render(*given)\nend\n" }
    assert_equal "::Parcel", typed.("rows(\"crates/subnav\")\n", texts: helper)
    assert_equal "::Integer | ::Parcel | nil", typed.("rows(\"parcels/row\")\n", texts: helper)
    assert_equal "::Integer | ::Parcel | nil", typed.("rows(@parcel)\n", texts: helper)
    assert_equal "::Parcel", typed.("1\n", texts: helper)
    # A helper that spells the partial, which the facts name no caller of.
    spells = ->(name) { { "app/helpers/rows_helper.rb" => "module RowsHelper\n  def crate_row = render(\"#{name}\")\nend\n" } }
    assert_equal "::Integer | ::Parcel | nil", typed.("crate_row\n", texts: spells.("parcels/row"))
    assert_equal "::Integer | ::Parcel | nil", typed.("crate_row\n", texts: spells.("row"))
    assert_equal "::Parcel", typed.("crate_row\n", texts: spells.("crates/row"))
    assert_equal "::Parcel | nil", typed.("1\n", texts: spells.("parcels/row"))
  end

  def test_a_before_action_and_a_render_after_a_write_both_count
    found = decide([template("app/views/parcels/edit.html.erb", "@parcel.weight\n")])

    assert_equal ["::Parcel", nil], found.fetch([VIEW, "@parcel"])
  end

  def test_a_direct_call_cannot_rely_on_a_filter_before_render
    page = template("app/views/parcels/edit.html.erb", "@parcel.weight")
    files = { "lib/preview.rb" => "def preview(controller) = controller.edit" }
    type, reason = decide([page], files:).fetch([VIEW, "@parcel"])
    assert_nil type
    assert_match(/can end before it writes/, reason)
  end

  def test_a_render_that_no_action_runs_first_keeps_the_page_untyped
    page = template("app/views/parcels/show.html.erb", "@parcel.weight\n")
    gate = ->(body) { PARCELS.sub("  before_action :find_parcel, only: [:edit]", "  prepend_before_action :gate").sub("  private\n", "  private\n\n  def gate = #{body}\n") }
    found = ->(text: PARCELS, files: {}) { decide([page], text:, files:).fetch([VIEW, "@parcel"]).first }

    ["default_render", "render_to_string", "respond_with(1)", "render_to_body", "render_to_string(:show)"].each { |body| assert_nil found.(text: gate.(body)), body }
    assert_equal "::Parcel", found.(text: gate.("render_to_string(plain: \"a\")"))
    ["ParcelsController.render(:show)", "ActionController::Base.render(template: \"parcels/show\")", "ParcelsController.renderer.new.then { |one| one.render(name) }",
     "ParcelsController.public_send(:render, :show)"].each { |body| assert_nil found.(files: { "app/models/more.rb" => "def run(name) = #{body}\n" }), body }
    ["ParcelsController.render(:index)", "ParcelsController.render(partial: \"parcels/row\")", "markdown.render(name)"].each { |body| assert_equal "::Parcel", found.(files: { "app/models/more.rb" => "def run(name) = #{body}\n" }), body }
    assert_nil found.(files: { "app/models/more.rb" => "def run(page, name) = page.render(name)\n", "app/models/give.rb" => "More.new.run(ParcelsController, :show)\n" })
    assert_nil found.(files: { "app/controllers/other_controller.rb" => "class OtherController < ApplicationController\n  def self.local_prefixes = [\"parcels\"]\nend\n" })
  end

  SMALL = <<~RUBY
    class SmallParcelsController < ParcelsController
      def index
        @parcel = 1
      end
    end
  RUBY

  # The parcels controller with one below it, which runs the actions it is
  # given and shares what it inherits.
  def two(actions, text = SMALL)
    first = controller(PARCELS, %w[show index edit update])
    own = text.lines.index { _1.include?("def index") }
    defined = own ? first.defined.merge("index" => Sigfactory::Facts::Place.new(path: "app/controllers/small_parcels_controller.rb", line: own + 1)) : first.defined
    [first, first.with(name: "::SmallParcelsController", actions:, defined:)]
  end

  def small(page, listed, actions: %w[show index edit update], rows: [row("::Parcel"), row("::Integer", owner: "::SmallParcelsController")], text: SMALL)
    decide([page.with(default_render: listed)], controllers: two(actions, text), rows:, files: { "app/controllers/small_parcels_controller.rb" => text })
  end

  def test_a_controller_below_that_renders_the_page_gives_its_type_too
    page = template("app/views/parcels/show.html.erb", "@parcel.weight\n")

    assert_equal ["::Integer | ::Parcel", nil], small(page, %w[::ParcelsController#show ::SmallParcelsController#show]).fetch([VIEW, "@parcel"])
    index = template("app/views/parcels/index.html.erb", "@parcel.weight\n")
    assert_nil small(index, %w[::ParcelsController#index ::SmallParcelsController#index]).fetch([VIEW, "@parcel"]).first
  end

  def test_a_controller_above_or_with_a_page_of_its_own_renders_none
    page = template("app/views/small_parcels/index.html.erb", "@parcel.weight\n", owners: ["::SmallParcelsController"])
    listed = page.with(default_render: %w[::SmallParcelsController#index])
    row = ->(one) { decide([one], controllers: two(%w[index]), rows: [row("::Integer", owner: "::SmallParcelsController")], files: { "app/controllers/small_parcels_controller.rb" => SMALL }) }

    assert_equal ["::Integer"], row.(listed).values.map(&:first)
    assert_equal ["ParcelsController runs the action index too, #{LEFT}"], row.(page).values.map(&:last), "a page the booted app lists for no controller"
    show = template("app/views/parcels/show.html.erb", "@parcel.weight\n")
    assert_equal ["::Parcel", nil], small(show, %w[::ParcelsController#show]).fetch([VIEW, "@parcel"])
  end

  def test_what_the_booted_app_says_of_a_callback_counts_as_a_write
    page = template("app/views/parcels/index.html.erb", "@parcel.weight\n")
    texts = { "app/controllers/parcels_controller.rb" => PARCELS }
    ask = lambda do |action|
      ahead = Struct.new(:action) { def enters?(owner, one, name) = [owner, one, name] == ["::ParcelsController", action, "@parcel"] }.new(action)
      Sigfactory::ViewVariables::Decision.new(texts, facts([controller(PARCELS, %w[show index edit update])]), [page], ahead:).variables([row("::Parcel")], []).map(&:type)
    end

    assert_equal ["::Parcel"], ask.("index")
    assert_equal ["::Parcel | nil"], ask.("show")
  end

  def test_a_return_to_the_action_needs_a_write
    page = template("app/views/parcels/edit.html.erb", "@parcel.weight")
    write = "@parcel = Parcel.find(params[:id])"
    Hegel.test(test_cases: 32, seed: 7) do |tc|
      helper = tc.draw(booleans)
      written = tc.draw(booleans)
      other = tc.draw(booleans)
      body = [written ? write : nil, "return if closed?", written ? nil : write, other ? "render :show" : nil].compact
      body.unshift("load_item", "end", "def load_item") if helper
      text = PARCELS.sub("def find_parcel\n    #{write}", "def find_parcel\n    #{body.join("\n    ")}")
      found = decide([page], text:)
      assert_equal written, found.fetch([VIEW, "@parcel"]).first == "::Parcel", text
    end
  end

  def test_the_callback_write_must_come_from_the_method_rails_found
    page = template("app/views/parcels/edit.html.erb", "@parcel.weight")
    current = controller(PARCELS, %w[edit update])
    places = current.defined.merge("find_parcel" => place(PARCELS, "index"))
    found = decide([page], controllers: [current.with(defined: places)])
    assert_nil found.fetch([VIEW, "@parcel"]).first
  end

  def test_an_action_that_ends_with_no_write_keeps_it_untyped
    found = decide([template("app/views/parcels/index.html.erb", "@parcel.weight\n")])

    assert_equal [nil, "ParcelsController#index can end before it writes @parcel, #{LEFT}"], found.fetch([VIEW, "@parcel"])
  end

  def test_a_render_before_the_write_keeps_it_untyped
    text = PARCELS.sub("    @parcel = Parcel.find(params[:id])\n    render :edit\n", "    render :edit\n    @parcel = Parcel.find(params[:id])\n")
    found = decide([template("app/views/parcels/edit.html.erb", "@parcel.weight\n")], text:)
    line = text.lines.index { _1.include?("render :edit") } + 1

    assert_equal [nil, "app/controllers/parcels_controller.rb:#{line} renders before ParcelsController#update writes @parcel, #{LEFT}"], found.fetch([VIEW, "@parcel"])
  end

  def test_a_return_before_the_write_counts_only_when_it_redirects
    guarded = PARCELS.sub("  def show\n", "  def show\n    return redirect_to(root_path) unless params[:id]\n")
    bare = PARCELS.sub("  def show\n", "  def show\n    return unless params[:id]\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_equal ["::Parcel", nil], decide(show, text: guarded).fetch([VIEW, "@parcel"])
    assert_equal [nil, "app/controllers/parcels_controller.rb:5 returns before ParcelsController#show writes @parcel, #{LEFT}"],
                 decide(show, text: bare).fetch([VIEW, "@parcel"])
  end

# A return of head ends the request only as Action Controller defines
# head; one the app defines may return nil, and Rails then renders the
# template, which reads the variable before the write.
def test_a_return_of_a_halting_call_the_app_defines_needs_a_write
  headed = PARCELS.sub("  def show\n", "  def head(*) = nil\n\n  def show\n    return head(:ok) unless params[:id]\n")
  show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
  assert_match(/returns before ParcelsController#show writes @parcel, #{LEFT}\z/, decide(show, text: headed).fetch([VIEW, "@parcel"]).last)
  kept = PARCELS.sub("  def show\n", "  def show\n    return head(:ok) unless params[:id]\n")
  assert_equal ["::Parcel", nil], decide(show, text: kept).fetch([VIEW, "@parcel"])
end

  def test_a_return_of_a_halting_call_defined_without_a_def_needs_a_write
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    ["define_method(\"head\") { |*| nil }", "attr_reader :head"].each do |line|
      headed = PARCELS.sub("  def show\n", "  #{line}\n\n  def show\n    return head(:ok) unless params[:id]\n")
      assert_match(/returns before ParcelsController#show writes @parcel, #{LEFT}\z/, decide(show, text: headed).fetch([VIEW, "@parcel"]).last, line)
    end
  end

  def test_a_render_the_text_does_not_name_keeps_every_page_untyped
    text = PARCELS.sub("    render :edit\n", "    render params[:view]\n")
    found = decide([template("app/views/parcels/show.html.erb", "@parcel.weight\n")], text:)

    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_render_outside_an_action_keeps_it_untyped
    text = PARCELS.sub("  def find_parcel\n", "  def missing\n    render :show\n  end\n\n  def find_parcel\n")
    found = decide([template("app/views/parcels/show.html.erb", "@parcel.weight\n")], text:)

    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  # A text hands the controller on, so a render on any object may be its own,
  # but not one that a class of the app writes.
  def test_a_render_that_a_class_of_the_app_writes_runs_no_page
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "test/kept_test.rb" => "keep(ParcelsController)\n", "app/helpers/labels_helper.rb" => "module LabelsHelper\n  def label = Label.new(self).render\nend\n" }

    assert_equal ["::Parcel", nil], decide(show, files: { **files, "app/helpers/label.rb" => "class Label\n  def render = nil\nend\n" }).fetch([VIEW, "@parcel"])
    assert_match(/labels_helper.rb:2 renders .* outside an action/, decide(show, files:).fetch([VIEW, "@parcel"]).last)
  end

  def test_a_partial_takes_the_views_of_the_templates_that_render_it
    show = template("app/views/parcels/show.html.erb", "render \"row\"\n")
    row = template("app/views/parcels/_row.html.erb", "@parcel.weight\n", rendered_by: ["app/views/parcels/show.html.erb"])
    from_code = template("app/views/parcels/_row.html.erb", "@parcel.weight\n", rendered_by: ["::ParcelsController"])
    unknown = template("app/views/parcels/_row.html.erb", "@parcel.weight\n")

    assert_equal ["::Parcel", nil], decide([show, row]).fetch([VIEW, "@parcel"])
    assert_equal [nil, "ParcelsController renders app/views/parcels/_row.html.erb from its code, #{LEFT}"], decide([show, from_code]).fetch([VIEW, "@parcel"])
    assert_equal [nil, "a render sigfactory cannot read may run app/views/parcels/_row.html.erb, #{LEFT}"], decide([show, unknown]).fetch([VIEW, "@parcel"])
  end

  def test_a_variable_a_template_writes_or_the_controller_leaves_untyped_stays_untyped
    show = template("app/views/parcels/show.html.erb", "@parcel.weight\n")
    writing = template("app/views/parcels/edit.html.erb", "@parcel = nil\n")

    assert_equal [nil, "a template writes it too, #{LEFT}"], decide([show, writing]).fetch([VIEW, "@parcel"])
    assert_equal [nil, "ParcelsController leaves @parcel untyped, #{LEFT}"],
                 decide([show], rows: [row(nil, reason: "why")]).fetch([VIEW, "@parcel"])
    assert_equal [nil, "ParcelsController never writes it, #{LEFT}"], decide([show], rows: []).fetch([VIEW, "@parcel"])
  end

  # A page that another controller may run before the write: that one has no
  # row where only the controllers below it mix the writer in.
  def test_a_concern_of_the_controllers_below_writes_on_none_of_the_class_above
    text = PARCELS.sub("  def show\n", "  def show\n    return unless params[:id]\n")
    kept = "module Kept\n  def keep = @parcel = 1\nend\n"
    write = Sigfactory::Results::Assignment.new(path: "app/controllers/concerns/kept.rb", line: 2, owner: "::Kept", name: "@parcel", type: "::Integer", within: "keep", singleton: false)
    crates = "class CratesController < ApplicationController\n  def index = render(\"parcels/show\")\nend\n"
    known = facts([controller(text, %w[show]), controller(crates, %w[index]).with(name: "::CratesController")])
    known = known.with(namespaces: [*known.namespaces, known.namespaces.first.with(name: "CratesController", superclass: "ActionController::Base", includes: [], prepends: [])])
    decided = lambda do |into|
      decision = Sigfactory::ViewVariables::Decision.new({ "app/controllers/parcels_controller.rb" => text, "app/controllers/crates_controller.rb" => crates, "app/controllers/concerns/kept.rb" => kept },
                                                         known, [template("app/views/parcels/show.html.erb", "@parcel.weight\n")])
      found = decision.variables([row("::Parcel")], [write], mixed: into).find { _1.owner == VIEW && _1.name == "@parcel" }
      [found.type, found.reason.to_s[/the write at \S+ may land|\A\z/]]
    end

    assert_equal [nil, "the write at app/controllers/concerns/kept.rb:2 may land"], decided.(->(_, _) { true })
    asked = [] #: Array[[String, String]]
    assert_equal ["::Parcel | nil", ""], decided.(->(*pair) { (asked << pair) && false })
    assert_equal [["::Kept"], true], [asked.map(&:last).uniq, asked.map(&:first).include?("::CratesController")]
  end

def write(type, line: 4)
  Sigfactory::Results::Assignment.new(path: "app/controllers/parcels_controller.rb", line:, owner: "::ParcelsController", name: "@parcel", type:,
                                      within: "show", singleton: false)
end

def test_the_view_drops_the_nil_of_a_read_before_any_write
  show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

  assert_equal ["::Parcel", nil], decide(show, rows: [row("::Parcel | nil")], writes: [write("::Parcel")]).fetch([VIEW, "@parcel"])
end

def test_a_value_that_can_be_nil_keeps_its_nil
  show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
  rows = [row("::Parcel | nil")]

  assert_equal ["::Parcel | nil", nil], decide(show, rows:, writes: [write("::Parcel"), write("::Parcel?", line: 9)]).fetch([VIEW, "@parcel"])
  assert_equal ["::Parcel | nil", nil], decide(show, rows:).fetch([VIEW, "@parcel"])
end

  CHANGERS = {
    "itself" => ["@parcel = nil\n", ["change_parcel\n@parcel.weight\n"], nil],
    "through another method" => ["@parcel = nil\n", ["change_later\n@parcel.weight\n"], nil],
    "in a partial of the same view" => ["@parcel = nil\n", ["render \"row\"\n@parcel.weight\n", "change_parcel\n"], nil],
    "and no template calls it" => ["@parcel = nil\n", ["@parcel.weight\n"], "::Parcel | nil"]
  }.freeze

  # The checker reads the variable through a local, so a helper that writes
  # it in the middle of the template would go unseen.
  CHANGERS.each do |shape, (body, (page, partial), type)|
    define_method("test_a_helper_that_writes_a_variable_that_can_be_nil_#{shape.tr(" ", "_")}") do
      pages = [template("app/views/parcels/show.html.erb", page)]
      pages << template("app/views/parcels/_row.html.erb", partial, rendered_by: ["app/views/parcels/show.html.erb"]) if partial
      files = { "app/helpers/parcel_changes.rb" => "module ParcelChanges\n  def change_parcel\n    #{body}  end\n\n  def change_later = change_parcel\nend\n" }

      found, reason = decide(pages, rows: [row("::Parcel | nil")], files:).fetch([VIEW, "@parcel"])
      type ? assert_equal(type, found) : assert_nil(found)
      type ? assert_nil(reason) : assert_match(/ may change it after a test, #{LEFT}\z/, reason)
    end
  end

  def test_a_mailer_renders_at_mail
    mailer = <<~RUBY
      class ReceiptMailer < ActionMailer::Base
        def receipt(order)
          @order = order
          mail(to: order.email)
        end

        def order_mention(order)
          mail(to: order.email)
          @order = order
        end
      end
    RUBY
    view = "::Sigfactory::Views::ReceiptMailer"
    rows = [row("::Order", owner: "::ReceiptMailer", name: "@order")]
    receipt = template("app/views/receipt_mailer/receipt.html.erb", "@order.number\n", owners: ["::ReceiptMailer"])
    mention = template("app/views/receipt_mailer/order_mention.html.erb", "@order.number\n", owners: ["::ReceiptMailer"])
    files = { "app/mailers/receipt_mailer.rb" => mailer }

    assert_equal ["::Order", nil], decide([receipt], rows:, files:).fetch([view, "@order"])
    assert_equal [nil, "app/mailers/receipt_mailer.rb:8 renders before ReceiptMailer#order_mention writes @order, #{LEFT}"],
                 decide([receipt, mention], rows:, files:).fetch([view, "@order"])
  end

  def test_a_mail_in_another_folder_renders_the_page_of_that_folder
    mailer = ->(lines) { "class NotesMailer < ActionMailer::Base\n#{lines}\nend\n" }
    show = template("app/views/parcels/show.html.erb", "@parcel.weight\n")
    read = ->(lines) { decide([show], files: { "app/mailers/notes_mailer.rb" => mailer.(lines) }).fetch([VIEW, "@parcel"]) }

    ["  def show = mail", "  def note = mail(subject: \"a\")", "  def note\n    headers[\"X-#{1}\"] = \"a\"\n    mail\n  end"].each { |lines| assert_equal ["::Parcel", nil], read.(lines), lines }
    ["  default template_path: \"parcels\"\n  def show = mail", "  def self.mailer_name = \"parcels\"\n  def show = mail", "  self.mailer_name = \"parcels\"\n  def show = mail",
     "  def self.controller_path = \"parcels\"\n  def show = mail", "  def note = mail(template_path: \"parcels\", template_name: \"show\")"].each do |lines|
      type, reason = read.(lines)
      assert_nil type, lines
      assert_match(/notes_mailer/, reason, lines)
    end
  end

  def outside_respond(arms)
    PARCELS.sub("class ParcelsController < ApplicationController\n", <<~RUBY)
      class ParcelsController < ApplicationController
        rescue_from RuntimeError do
          respond_to do |format|
      #{arms}
          end
        end

    RUBY
  end

  def test_a_respond_to_whose_every_arm_renders_no_template_is_no_render_of_the_page
    text = outside_respond(<<~ARMS.chomp)
            format.html { render plain: "missing" }
            format.json { render json: { error: "missing" } }
            format.any { head :not_found }
    ARMS
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_equal ["::Parcel", nil], decide(show, text:).fetch([VIEW, "@parcel"])
  end

  def test_a_respond_to_that_renders_a_template_stays_untyped
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    bare = outside_respond("            format.html\n            format.json { render json: { error: \"missing\" } }")
    named = outside_respond("            format.html { render :show }\n            format.json { render json: { error: \"missing\" } }")

    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 decide(show, text: bare).fetch([VIEW, "@parcel"]).last)
    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 decide(show, text: named).fetch([VIEW, "@parcel"]).last)
  end

  def test_a_named_render_in_a_private_method_is_typed_when_every_caller_writes_first
    text = PARCELS.sub("    @parcel = Parcel.find(params[:id])\n  end\n\n  def index",
                       "    @parcel = Parcel.find(params[:id])\n    draw_show\n  end\n\n  def index")
                 .sub("  def find_parcel\n", "  def draw_show\n    render :show\n  end\n\n  def find_parcel\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_equal ["::Parcel", nil], decide(show, text:).fetch([VIEW, "@parcel"])
  end

  def drawing_show
    PARCELS.sub("    @parcel = Parcel.find(params[:id])\n  end\n\n  def index",
                "    @parcel = Parcel.find(params[:id])\n    draw_show\n  end\n\n  def index")
          .sub("  def find_parcel\n", "  def draw_show\n    render :show\n  end\n\n  def find_parcel\n")
  end

  def test_a_model_send_beside_a_named_render_still_types
    files = {
      "app/models/parcel.rb" => <<~RUBY
        class Parcel
          def label(key)
            send(key)
          end

          def other(record, key)
            record.public_send(key)
          end
        end
      RUBY
    }
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_equal ["::Parcel", nil], decide(show, text: drawing_show, files:).fetch([VIEW, "@parcel"])
  end

  def test_a_controller_send_with_no_literal_name_keeps_the_named_render_untyped
    text = drawing_show.sub("  def index\n    @parcels = Parcel.all\n  end",
                            "  def index\n    @parcels = Parcel.all\n    send(key)\n  end")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    found = decide(show, text:)
    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_send_on_the_controller_constant_keeps_the_named_render_untyped
    files = {
      "app/models/parcel.rb" => <<~RUBY
        class Parcel
          def relay(key)
            ParcelsController.public_send(key)
          end
        end
      RUBY
    }
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    found = decide(show, text: drawing_show, files:)
    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_block_callback_that_calls_the_named_render_stays_untyped
    text = drawing_show.sub("  before_action :find_parcel, only: [:edit]\n",
                            "  before_action :find_parcel, only: [:edit]\n  before_action { draw_show if params[:early] }\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 decide(show, text:).fetch([VIEW, "@parcel"]).last)
  end

  def test_a_rescue_from_block_that_calls_the_named_render_stays_untyped
    text = drawing_show.sub("  before_action :find_parcel, only: [:edit]\n",
                            "  before_action :find_parcel, only: [:edit]\n  rescue_from RuntimeError do\n    draw_show\n  end\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 decide(show, text:).fetch([VIEW, "@parcel"]).last)
  end

  def test_a_module_def_that_calls_the_named_render_stays_untyped
    drawing = drawing_show.sub("class ParcelsController < ApplicationController\n",
                               "class ParcelsController < ApplicationController\n  include Drawing\n")
    text = <<~RUBY + drawing
      module Drawing
        def draw_early = draw_show
      end
    RUBY
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 decide(show, text:).fetch([VIEW, "@parcel"]).last)
  end

  def test_a_named_render_whose_caller_has_not_written_stays_untyped
    text = PARCELS.sub("  def show\n    @parcel = Parcel.find(params[:id])\n  end",
                       "  def show\n    draw_show\n    @parcel = Parcel.find(params[:id])\n  end")
                 .sub("  def find_parcel\n", "  def draw_show\n    render :show\n  end\n\n  def find_parcel\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                 decide(show, text:).fetch([VIEW, "@parcel"]).last)
  end

  CARDS = <<~RUBY
    module ParcelCards
      def draw_card(*args)
        capture do
          render(*args)
        end
      end
    end
  RUBY

  def helper_pages(index_code)
    [
      template("app/views/parcels/show.html.erb", "@parcel.weight\n"),
      template("app/views/parcels/index.html.erb", index_code)
    ]
  end

  def test_every_caller_passing_a_literal_types_the_variable
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
  end

  def test_one_caller_passing_a_variable_stays_untyped
    pages = helper_pages("draw_card(params[:view])\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    found = decide(pages, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_helper_render_with_no_caller_does_not_block_the_page
    pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
  end

  def test_a_model_send_beside_a_literal_caller_still_types
    pages = helper_pages("draw_card(\"index\")\n")
    files = {
      "app/helpers/parcel_cards.rb" => CARDS,
      "app/models/parcel.rb" => <<~RUBY
        class Parcel
          def label(key)
            send(key)
          end
        end
      RUBY
    }

    assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
  end

  def test_a_controller_send_with_no_literal_name_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("send(key)")

    found = decide(pages, text:, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_no_caller_and_a_reachable_send_stays_untyped
    pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("send(key)")

    found = decide(pages, text:, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_splat_caller_stays_untyped
    pages = helper_pages("draw_card(*names)\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    found = decide(pages, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def sending_draw_card(call)
    PARCELS.sub("  def index\n    @parcels = Parcel.all\n  end",
                "  def index\n    @parcels = Parcel.all\n    #{call}\n  end")
  end

  def test_a_send_of_the_helper_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("send(:draw_card, params[:view])")

    found = decide(pages, text:, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  # The code of a compiled ERB template ends with a read of the buffer that
  # Action View writes to, which no controller writes.
  def test_the_buffer_of_action_view_is_no_variable_of_the_app
    page = template("app/views/parcels/show.html.erb", "@output_buffer.safe_append=(@parcel.to_s);\n@output_buffer\n")

    assert_equal [[VIEW, "@parcel"]], decide([page]).keys
  end

  def test_a_public_send_of_the_helper_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("public_send(:draw_card, params[:view])")

    found = decide(pages, text:, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_method_object_of_the_helper_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("method(:draw_card).call(params[:view])")

    found = decide(pages, text:, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_send_of_the_helper_in_a_template_stays_untyped
    pages = helper_pages("draw_card(\"index\")\nsend(:draw_card, params[:view])\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    found = decide(pages, files:)
    assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  def test_a_literal_of_this_template_still_needs_the_write_first
    text = PARCELS.sub("  def show\n    @parcel = Parcel.find(params[:id])\n  end",
                       "  def show\n    draw_card(\"show\")\n    @parcel = Parcel.find(params[:id])\n  end")
    pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    found = decide(pages, text:, files:)
    assert_match(/renders before ParcelsController#show writes @parcel, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
  end

  # The caller's literal is what render gets only where the helper hands
  # on its first parameter untouched, and every way into the helper is a
  # call of its own name. Each of these keeps the page untyped.
  HANDED_ON = {
    "a later parameter" => ["  def draw_card(title, name)\n    render(name)\n  end\n", "draw_card(\"index\", params[:view])\n"],
    "a reassigned parameter" => ["  def draw_card(name)\n    name = params[:view]\n    render(name)\n  end\n", "draw_card(\"index\")\n"],
    "a block parameter of the same name" => ["  def draw_card(name)\n    [params[:view]].each { |name| render(name) }\n  end\n", "draw_card(\"index\")\n"],
    "an alias" => ["  def draw_card(*args)\n    render(*args)\n  end\n  alias draw draw_card\n", "draw_card(\"index\")\ndraw(params[:view])\n"],
    "alias_method" => ["  def draw_card(*args)\n    render(*args)\n  end\n  alias_method :draw, :draw_card\n", "draw_card(\"index\")\ndraw(params[:view])\n"],
    "an index write on the rest array" => ["  def draw_card(*args)\n    args[0] = params[:view]\n    render(*args)\n  end\n", "draw_card(\"index\")\n"],
    "a change of the parameter in place" => ["  def draw_card(name)\n    name.replace(params[:view])\n    render(name)\n  end\n", "draw_card(+\"index\")\n"],
    "the parameter passed to another method" => ["  def draw_card(name)\n    retitle(name)\n    render(name)\n  end\n", "draw_card(+\"index\")\n"],
    "an implicit super" => ["  def draw_card(name)\n    super\n    render(name)\n  end\n", "draw_card(\"index\")\n"]
  }.freeze

  HANDED_ON.each do |shape, (body, index)|
    define_method("test_#{shape.tr(" ", "_")}_stays_untyped") do
      files = { "app/helpers/parcel_cards.rb" => "module ParcelCards\n#{body}end\n" }
      found = decide(helper_pages(index), files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  SCOPED = <<~RUBY
    module ParcelScoped
      extend ActiveSupport::Concern

      included do
        before_action :find_parcel
      end

      private

      def find_parcel
        @parcel = Parcel.find(params[:parcel_id])
      end
    end
  RUBY

  SCOPED_PATH = "app/controllers/concerns/parcel_scoped.rb"

  # A controller whose before_action is a concern's def, at the place the
  # booted app gives for it.
  def scoped(concern = SCOPED, line: nil)
    text = "class ParcelsController < ApplicationController\n  include ParcelScoped\n\n  def show\n  end\nend\n"
    line ||= concern.lines.index { _1.include?("def find_parcel") } + 1
    defined = { "show" => Sigfactory::Facts::Place.new(path: "app/controllers/parcels_controller.rb", line: 4),
                "find_parcel" => Sigfactory::Facts::Place.new(path: SCOPED_PATH, line:) }
    callbacks = [Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: nil, except: [], conditional: false)]
    current = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: %w[show], callbacks:, defined:)
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    decide(show, text:, controllers: [current], files: { SCOPED_PATH => concern }).fetch([VIEW, "@parcel"])
  end

  def test_a_before_action_a_concern_defines_keeps_it_untyped
    assert_equal [nil, "ParcelsController#show can end before it writes @parcel, #{LEFT}"], scoped
  end
end
