# frozen_string_literal: true

require "test_helper"
require "sigfactory/view_holds"

# Which templates find a value in a variable that may be nil, on a made-up
# controller of parcels: a page that is rendered only after a test, and what
# stands between the test and the render.
class ViewHoldsTest < Minitest::Test
  OWNER = "::ParcelsController"
  VIEW = "::Sigfactory::Views::ParcelsController"

  PARCELS = <<~RUBY
    class ParcelsController < ApplicationController
      before_action :find_parcel, except: :show

      def show
        if @parcel = Parcel.find_by(code: params[:code])
          render :confirm
        else
          reject
        end
      end

      def create
        if @parcel
          render :confirm
        else
          reject
        end
      end

      def update
        if @parcel.nil?
          reject
        elsif params[:sure] != "1"
          @error = "Say that you are sure."
          render :confirm
        else
          render :sent
        end
      end

      private

      def find_parcel
        @parcel = Parcel.find_by(code: params[:code])
      end

      def reject
        render :show, status: :unprocessable_entity
      end
    end
  RUBY

  def held(text = PARCELS, files: {}, pages: %w[show confirm sent], actions: %w[show create update], more: [], written: Set.new, routes: [], nils: %w[nil? to_s inspect], places: {})
    path = "app/controllers/parcels_controller.rb"
    defined = text.lines.each_with_index.filter_map { |line, at| (name = line[/def (\w+)/, 1]) && [name, Sigfactory::Facts::Place.new(path:, line: at + 1)] }.to_h
    defined.merge!(places.transform_values { |(file, line)| Sigfactory::Facts::Place.new(path: file, line:) })
    callback = Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: nil, except: ["show"], conditional: false)
    controller = Sigfactory::Facts::Controller.new(name: OWNER, actions:, callbacks: [callback], defined:)
    view = Sigfactory::Facts::View.new(owner: OWNER, helpers: [], helper_methods: [])
    facts = Shop.facts.with(controllers: [controller], views: [view], routes:, nil_answers: nils)
    templates = [*pages.map { page(_1) }, *more]
    row = Sigfactory::Results::Variable.new(owner: OWNER, name: "@parcel", type: "::Parcel | nil", reason: nil)
    Sigfactory::ViewHolds.over({ path => text, **files }, facts, templates, written:, above: ->(_, name) { %w[default_render render lookup_context].include?(name) }).held([row], { VIEW => ["@parcel"] }).keys.map { File.basename(_1, ".html.erb") }
  end

  def page(name, code = "@parcel.weight\n", rendered_by: nil)
    Sigfactory::Facts::Template.new(default_render: [], path: "app/views/parcels/#{name}.html.erb", handler: "erb", format: "html", owner: OWNER, owners: [OWNER], rendered_by:, locals: nil,
                                    undeclared_locals: nil, streamed: nil, unrendered: nil, code:, unread: nil)
  end

  def test_a_page_that_only_a_test_leads_to_finds_a_value
    assert_equal %w[confirm sent], held
  end

  def test_a_partial_of_such_pages_finds_one_too
    row = page("_row", rendered_by: ["app/views/parcels/confirm.html.erb"])

    assert_equal %w[confirm sent _row], held(more: [row])
    assert_equal %w[confirm sent], held(more: [row.with(rendered_by: ["app/views/parcels/confirm.html.erb", "app/views/parcels/show.html.erb"])])
    assert_equal %w[confirm sent], held(more: [row.with(rendered_by: nil)])
  end

  # Each change lets one render of a page run with nil.
  def test_one_render_without_a_test_keeps_the_nil
    {
      "a render before the test" => ["def create\n", "def create\n    return render(:confirm) if params[:raw]\n", %w[sent]],
      "a write after the test" => ["  if @parcel\n      render :confirm", "  if @parcel\n      @parcel = Parcel.find_by(code: 1)\n      render :confirm", %w[sent]],
      "a method that writes it" => ["  if @parcel\n      render :confirm", "  if @parcel\n      find_parcel\n      render :confirm", %w[sent]],
      "a write in what the render is given" => ["  if @parcel\n      render :confirm", "  if @parcel\n      render :confirm, status: (@parcel = nil).to_i", %w[sent]],
      "a write in a block around it" => ["  if @parcel\n      render :confirm", "  if @parcel\n      respond_to { |format| @parcel = nil; format.html { render :confirm } }", %w[sent]],
      "a write later in a loop" => ["  if @parcel\n      render :confirm", "  if @parcel\n      2.times { render(:confirm) if params[:raw]; @parcel = nil }", %w[sent]],
      "a name that the text does not give" => ["  if @parcel\n      render :confirm", "  if @parcel\n      render params[:page]", []],
      "a rescue" => ["      render :sent\n    end\n", "      render :sent\n    end\n  rescue ArgumentError\n    render :sent\n", %w[confirm]],
      "the test turned round" => ["  if @parcel.nil?\n", "  if @parcel\n", %w[]]
    }.each do |what, (from, to, left)|
      changed = PARCELS.sub(from, to)
      refute_equal PARCELS, changed, what
      assert_equal left, held(changed), what
    end
  end

  # Code outside the controller that renders the page, or writes the variable.
  def test_code_elsewhere_keeps_the_nil
    {
      "another controller" => "class CratesController < ApplicationController\n  def index = render(\"parcels/confirm\")\nend\n",
      "the renderer" => "ParcelsController.renderer.render(:confirm)\n"
    }.each { |what, text| assert_equal %w[sent], held(files: { "app/models/other.rb" => text }), what }
    around = "module Sets\n  def render(...)\n    @parcel = nil\n    super\n  end\nend\n"
    assert_equal [], held(files: { "app/controllers/concerns/sets.rb" => around })
  end

  # Rails calls its own methods between the action and the page, so one that
  # the app puts in their place and that writes the variable ends every answer.
  # A super counts as a write, since another def of the app's may stand above.
  def test_a_def_in_place_of_a_method_of_the_library_keeps_the_nil
    with = ->(code) { held(PARCELS.sub("  private\n", "  private\n\n  #{code}\n")) }

    assert_equal [], with.("def default_render = (@parcel = nil; super)")
    assert_equal [], with.("def lookup_context = (forget if action_name == \"show\"; super)\n  def forget = @parcel = nil")
    assert_equal %w[confirm sent], with.("def default_render = (@other = nil; head(:ok))")
    assert_equal %w[confirm sent], with.("def forget = @parcel = nil")
  end

  # A def that a class body does not list in plain sight is one all the same:
  # under a condition, of one object, or under another name.
  def test_a_def_that_stands_elsewhere_or_goes_by_another_name_counts
    within = ->(code) { held(PARCELS.sub("  private\n", "  #{code}\n\n  private\n")) }
    finds = ->(code) { held(PARCELS.sub("    def find_parcel\n".delete_prefix("  "), "  def find_parcel\n    #{code}\n")) }
    acts = ->(code, call = "") { held(PARCELS.sub("  private\n", "  #{code}\n\n  private\n").sub("render :sent", "wipe\n      render :sent").sub("      reject\n    elsif", "      #{call.empty? ? "reject" : "#{call}\n      reject"}\n    elsif")) }

    assert_equal [], within.("if ENV[\"HOME\"]\n    def default_render = (@parcel = nil; super)\n  end")
    assert_equal [], finds.("def self.default_render = (@parcel = nil; super)")
    assert_equal [], within.("def wiping = @parcel = nil\n  alias default_render wiping")
    assert_equal [], within.("def wiping = @parcel = nil\n  alias_method :default_render, :wiping")
    assert_equal [], within.("def wiping = @parcel = nil\n  %w[default_render].each { alias_method _1, :wiping }")
    assert_equal %w[confirm sent], within.("def quiet = nil\n  alias default_render quiet")
    assert_equal %w[confirm sent], within.("if ENV[\"HOME\"]\n    def default_render = head(:ok)\n  end")

    assert_equal %w[confirm sent], acts.("")
    assert_equal %w[confirm], acts.("if ENV[\"HOME\"]\n    def wipe = @parcel = nil\n  end")
    assert_equal %w[confirm], acts.("def reset = @parcel = nil\n  alias wipe reset")
    assert_equal %w[confirm], acts.("def show_all = nil", "def self.wipe = @parcel = nil")
  end

  # A send runs an action with no callback before it: one that spells the name,
  # on any object, or one on self that spells none. Another object's send of a
  # name that the text does not give is no way into a controller.
  def test_a_send_of_the_action_keeps_the_nil
    text = "class ParcelsController < ApplicationController\n  before_action :find_parcel\n  def edit; end\n  private\n" \
           "  def find_parcel\n    @parcel = Parcel.find_by(code: 1)\n    head(:not_found) unless @parcel\n  end\nend\n"
    kept = ->(code) { held(text, files: { "app/models/other.rb" => "class Other\n  def go(one, name) = #{code}\nend\n" }, pages: %w[edit], actions: %w[edit]) }

    assert_equal %w[edit], kept.("one.send(name)")
    assert_equal [], kept.("one.send(:edit)")
    assert_equal [], held(text.sub("  private\n", "  def go = send(params[:name])\n  private\n"), pages: %w[edit], actions: %w[edit go])
  end

  # A before callback that goes on only with a value holds for the actions it
  # runs for, and not for a call of one that nothing guards.
  def test_a_callback_that_stops_the_request_leads_to_the_page
    text = "class ParcelsController < ApplicationController\n  before_action :find_parcel\n  def edit; end\n  def list = render(:index)\n  private\n" \
           "  def find_parcel\n    @parcel = Parcel.find_by(code: 1)\n    head(:not_found) unless @parcel\n  end\nend\n"
    pages = { pages: %w[edit index], actions: %w[edit list] }

    assert_equal %w[edit index], held(text, **pages)
    assert_equal %w[index], held(text.sub("  private\n", "  def list = (@parcel = nil; edit)\n  private\n").sub("def list = render(:index)", "def shown = render(:index)"), pages: %w[edit index], actions: %w[edit list shown])
    assert_equal [], held(text.sub("head(:not_found) unless @parcel", "logger.info(1) unless @parcel"), **pages)
  end

  # Code that Ruby may leave out has tested nothing, and what a def leaves
  # behind counts, not what its last test said.
  def test_code_that_may_not_run_stands_for_no_test
    kept = ->(body, more = "") {
      text = "class ParcelsController < ApplicationController\n  def show\n    @parcel = Parcel.find_by(code: 1)\n    #{body}\n  end\n#{more}end\n"
      held(text, pages: %w[show], actions: %w[show]).empty?
    }
    stop = "return head(:not_found) unless @parcel"

    ["@title = @parcel.weight", "all = [1, *@parcel.weight]", "@title = \"a \#{@parcel.weight}\"", stop, "#{stop}\n    title ||= @parcel.weight"].each { refute kept.(_1), _1 }
    ["title ||= @parcel.weight", "@title ||= @parcel.weight", "@title &&= @parcel.weight", "$title ||= @parcel.weight", "TITLE ||= @parcel.weight", "params[:title] ||= @parcel.weight", "other.title ||= @parcel.weight",
     "@other&.fill(@parcel.weight)", "for one in params[:all] do @parcel.weight end", "@title = defined?(@parcel.weight)", "1 if (params[:a])..(@parcel.weight)", "case 1\n    when 2, @parcel.weight then 3\n    end",
     "/\#{@parcel.weight}/o", "for one in params[:all] do #{stop} end", "begin\n      render_to_string(:show)\n    end while @parcel.weight"].each { assert kept.(_1), _1 }
    ["ensure\n    @parcel = nil", "begin\n      1\n    ensure\n      @parcel = nil\n    end", "(@one, @parcel), @two = params[:all]", "self.parcel, @one = nil, 1", "self.parcel &&= nil", "self.parcel ||= nil", "self[:a] ||= 1",
     "begin\n      @parcel = nil\n    end while params[:one]", "case 1\n    when (@parcel = nil) then 3\n    else 4\n    end"].each { assert kept.("#{stop}\n    #{_1}", "  attr_writer :parcel\n  def []=(name, value) = @parcel = nil\n"), _1 }
  end

  # The callback of `show` alone says nothing of the same def under another
  # name, and a module in front of the class, or a subclass, may answer the
  # calls that the def makes.
  def test_a_def_that_another_stands_in_for_keeps_the_nil
    text = "class ParcelsController < ApplicationController\n  before_action :find_parcel\n  def edit = notice\n  private\n  def notice = nil\n" \
           "  def find_parcel\n    @parcel = Parcel.find_by(code: 1)\n    head(:not_found) unless @parcel\n  end\nend\n"
    kept = ->(places = {}, files: {}) { held(text, files:, pages: %w[edit], actions: %w[edit show], places:) }
    writes = "\n  def notice = @parcel = nil\nend\n"

    assert_equal %w[edit], kept.()
    # find_parcel runs for every action but show.
    assert_equal [], kept.({ "show" => ["app/controllers/parcels_controller.rb", 3] })
    assert_equal [], kept.({ "find_parcel" => ["app/controllers/concerns/loose.rb", 2] })
    assert_equal [], kept.(files: { "app/controllers/concerns/loose.rb" => "module Loose#{writes}" })
    assert_equal [], kept.(files: { "app/controllers/crates_controller.rb" => "class CratesController < ParcelsController#{writes}" })
  end

  # A call that nil does not answer has raised where the variable held nil.
  def test_a_call_that_nil_does_not_answer_stands_for_a_test
    text = "class ParcelsController < ApplicationController\n  def show\n    @parcel = Parcel.find_by(code: 1)\n    @title = \"for \#{@parcel.name}\"\n  end\nend\n"
    pages = { pages: %w[show], actions: %w[show] }

    assert_equal %w[show], held(text, **pages)
    assert_equal [], held(text.sub("@parcel.name", "@parcel.to_s"), **pages)
    assert_equal [], held(text.sub("@parcel.name", "@parcel&.name"), **pages)
    assert_equal [], held(text.sub("@title =", "@title = params[:raw] &&"), **pages)
    assert_equal [], held(text.sub("  end\n", "  rescue NoMethodError\n    @title = 1\n  end\n"), **pages)
    assert_equal [], held(text.sub("  end\n", "    @parcel = nil if params[:raw]\n  end\n"), **pages)
    assert_equal [], held(text, nils: nil, **pages)
    assert_equal [], held(text, files: { "lib/none.rb" => "class NilClass\n  def name = \"none\"\nend\n" }, **pages)
  end

  # Rails runs an action for a page that has no method, where a route leads to
  # it, and nothing but the callbacks runs before the page.
  def test_a_route_to_a_page_with_no_action_keeps_the_nil
    route = Sigfactory::Facts::Route.new(lines: 1, path: "config/routes.rb", line: 1, controller: OWNER, action: "confirm", reason: nil)

    assert_equal %w[sent], held(routes: [route])
    assert_equal %w[confirm sent], held(routes: [route.with(controller: "::CratesController")])
    assert_equal %w[confirm sent], held(routes: [route.with(action: "create")])
    assert_equal [], held(routes: [route.with(controller: "*", action: "", reason: "the action is not fixed")])
    assert_equal [], held(files: { "lib/runs.rb" => "ParcelsController.action(params[:name])\n" })
  end

  # The page of an action that ends with no render of its own.
  def test_the_page_of_the_action_itself_needs_the_test_too
    guarded = "class ParcelsController < ApplicationController\n  def show\n    @parcel = Parcel.find_by(code: 1)\n    return head(:not_found) unless @parcel\n    @other = 1\n  end\nend\n"

    assert_equal %w[show], held(guarded, pages: %w[show], actions: %w[show])
    assert_equal [], held(guarded.sub("return head(:not_found) unless @parcel", "return unless @parcel"), pages: %w[show], actions: %w[show])
    assert_equal [], held(guarded.sub("return head(:not_found)", "logger.info(:none)"), pages: %w[show], actions: %w[show])
  end
end
