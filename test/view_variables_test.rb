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
  NILABLE = "it can be nil (`::Parcel | nil`), and the checker does not narrow it after a test in a template, #{LEFT}"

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
    view = Sigfactory::Facts::View.new(owner: "::ParcelsController", helpers: [], helper_methods: [])
    Shop.facts.with(controllers: [*Shop.facts.controllers, *controllers], views: [*Shop.facts.views, view])
  end

  def row(type, owner: "::ParcelsController", name: "@parcel", reason: nil)
    Sigfactory::Results::Variable.new(owner:, name:, type:, reason:)
  end

  def decide(templates, text: PARCELS, actions: %w[show index edit update], rows: [row("::Parcel")], controllers: nil, files: {}, writes: [])
    controllers ||= [controller(text, actions)]
    texts = { "app/controllers/parcels_controller.rb" => text, **files }
    Sigfactory::ViewVariables.decide(texts, facts(controllers), templates, rows, writes).to_h { [[_1.owner, _1.name], [_1.type, _1.reason]] }
  end

  def test_a_template_its_action_writes_before_its_end_reads_the_controllers_type
    found = decide([template("app/views/parcels/show.html.erb", "@parcel.weight\n")])

    assert_equal ["::Parcel", nil], found.fetch([VIEW, "@parcel"])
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

def write(type, line: 4)
  Sigfactory::Results::Assignment.new(path: "app/controllers/parcels_controller.rb", line:, owner: "::ParcelsController", name: "@parcel", type:,
                                      within: "show", singleton: false)
end

def test_the_view_drops_the_nil_of_a_read_before_any_write
  show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

  assert_equal ["::Parcel", nil], decide(show, rows: [row("::Parcel | nil")], writes: [write("::Parcel")]).fetch([VIEW, "@parcel"])
end

def test_a_value_that_can_be_nil_stays_untyped
  show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
  rows = [row("::Parcel | nil")]

  assert_equal [nil, NILABLE], decide(show, rows:, writes: [write("::Parcel"), write("::Parcel?", line: 9)]).fetch([VIEW, "@parcel"])
  assert_equal [nil, NILABLE], decide(show, rows:).fetch([VIEW, "@parcel"])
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

  def with_render_callers(flag)
    previous = ENV["SIGFACTORY_RENDER_CALLERS"]
    ENV["SIGFACTORY_RENDER_CALLERS"] = flag ? "1" : "0"
    yield
  ensure
    previous.nil? ? ENV.delete("SIGFACTORY_RENDER_CALLERS") : ENV["SIGFACTORY_RENDER_CALLERS"] = previous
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

  def test_with_the_switch_off_a_respond_to_that_renders_no_template_still_keeps_the_page_untyped
    text = outside_respond(<<~ARMS.chomp)
            format.html { render plain: "missing" }
            format.json { render json: { error: "missing" } }
            format.any { head :not_found }
    ARMS
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(false) do
      found = decide(show, text:)
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_respond_to_whose_every_arm_renders_no_template_is_no_render_of_the_page
    text = outside_respond(<<~ARMS.chomp)
            format.html { render plain: "missing" }
            format.json { render json: { error: "missing" } }
            format.any { head :not_found }
    ARMS
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(true) do
      assert_equal ["::Parcel", nil], decide(show, text:).fetch([VIEW, "@parcel"])
    end
  end

  def test_with_the_switch_on_a_respond_to_that_renders_a_template_stays_untyped
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    bare = outside_respond("            format.html\n            format.json { render json: { error: \"missing\" } }")
    named = outside_respond("            format.html { render :show }\n            format.json { render json: { error: \"missing\" } }")

    with_render_callers(true) do
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text: bare).fetch([VIEW, "@parcel"]).last)
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text: named).fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_named_render_in_a_private_method_is_typed_when_every_caller_writes_first
    text = PARCELS.sub("    @parcel = Parcel.find(params[:id])\n  end\n\n  def index",
                       "    @parcel = Parcel.find(params[:id])\n    draw_show\n  end\n\n  def index")
                 .sub("  def find_parcel\n", "  def draw_show\n    render :show\n  end\n\n  def find_parcel\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(false) do
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text:).fetch([VIEW, "@parcel"]).last)
    end
    with_render_callers(true) do
      assert_equal ["::Parcel", nil], decide(show, text:).fetch([VIEW, "@parcel"])
    end
  end

  def drawing_show
    PARCELS.sub("    @parcel = Parcel.find(params[:id])\n  end\n\n  def index",
                "    @parcel = Parcel.find(params[:id])\n    draw_show\n  end\n\n  def index")
          .sub("  def find_parcel\n", "  def draw_show\n    render :show\n  end\n\n  def find_parcel\n")
  end

  def test_with_the_switch_on_a_model_send_beside_a_named_render_still_types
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

    with_render_callers(true) do
      assert_equal ["::Parcel", nil], decide(show, text: drawing_show, files:).fetch([VIEW, "@parcel"])
    end
  end

  def test_with_the_switch_on_a_controller_send_with_no_literal_name_keeps_the_named_render_untyped
    text = drawing_show.sub("  def index\n    @parcels = Parcel.all\n  end",
                            "  def index\n    @parcels = Parcel.all\n    send(key)\n  end")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(true) do
      found = decide(show, text:)
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_send_on_the_controller_constant_keeps_the_named_render_untyped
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

    with_render_callers(true) do
      found = decide(show, text: drawing_show, files:)
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_block_callback_that_calls_the_named_render_stays_untyped
    text = drawing_show.sub("  before_action :find_parcel, only: [:edit]\n",
                            "  before_action :find_parcel, only: [:edit]\n  before_action { draw_show if params[:early] }\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(true) do
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text:).fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_rescue_from_block_that_calls_the_named_render_stays_untyped
    text = drawing_show.sub("  before_action :find_parcel, only: [:edit]\n",
                            "  before_action :find_parcel, only: [:edit]\n  rescue_from RuntimeError do\n    draw_show\n  end\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(true) do
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text:).fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_module_def_that_calls_the_named_render_stays_untyped
    drawing = drawing_show.sub("class ParcelsController < ApplicationController\n",
                               "class ParcelsController < ApplicationController\n  include Drawing\n")
    text = <<~RUBY + drawing
      module Drawing
        def draw_early = draw_show
      end
    RUBY
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(true) do
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text:).fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_switch_on_a_named_render_whose_caller_has_not_written_stays_untyped
    text = PARCELS.sub("  def show\n    @parcel = Parcel.find(params[:id])\n  end",
                       "  def show\n    draw_show\n    @parcel = Parcel.find(params[:id])\n  end")
                 .sub("  def find_parcel\n", "  def draw_show\n    render :show\n  end\n\n  def find_parcel\n")
    show = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]

    with_render_callers(true) do
      assert_match(/renders app\/views\/parcels\/show.html.erb outside an action of ParcelsController, #{LEFT}\z/,
                   decide(show, text:).fetch([VIEW, "@parcel"]).last)
    end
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

  def with_helper_renders(flag)
    previous = ENV["SIGFACTORY_HELPER_RENDERS"]
    if flag
      ENV["SIGFACTORY_HELPER_RENDERS"] = "1"
    else
      ENV["SIGFACTORY_HELPER_RENDERS"] = "0"
    end
    yield
  ensure
    previous.nil? ? ENV.delete("SIGFACTORY_HELPER_RENDERS") : ENV["SIGFACTORY_HELPER_RENDERS"] = previous
  end

  def helper_pages(index_code)
    [
      template("app/views/parcels/show.html.erb", "@parcel.weight\n"),
      template("app/views/parcels/index.html.erb", index_code)
    ]
  end

  def test_with_the_helper_switch_off_a_helper_render_the_text_does_not_name_keeps_the_page_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(false) do
      found = decide(pages, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

def test_the_helper_renders_are_on_unless_the_switch_says_0
  pages = helper_pages("draw_card(\"index\")\n")
  files = { "app/helpers/parcel_cards.rb" => CARDS }
  previous = ENV.delete("SIGFACTORY_HELPER_RENDERS")
  assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
ensure
  previous.nil? ? ENV.delete("SIGFACTORY_HELPER_RENDERS") : ENV["SIGFACTORY_HELPER_RENDERS"] = previous
end

  def test_with_the_helper_switch_on_every_caller_passing_a_literal_types_the_variable
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(true) do
      assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
    end
  end

  def test_with_the_helper_switch_on_one_caller_passing_a_variable_stays_untyped
    pages = helper_pages("draw_card(params[:view])\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(true) do
      found = decide(pages, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_a_helper_render_with_no_caller_does_not_block_the_page
    pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(true) do
      assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
    end
  end

  def test_with_the_helper_switch_on_a_model_send_beside_a_literal_caller_still_types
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

    with_helper_renders(true) do
      assert_equal ["::Parcel", nil], decide(pages, files:).fetch([VIEW, "@parcel"])
    end
  end

  def test_with_the_helper_switch_on_a_controller_send_with_no_literal_name_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("send(key)")

    with_helper_renders(true) do
      found = decide(pages, text:, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_no_caller_and_a_reachable_send_stays_untyped
    pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("send(key)")

    with_helper_renders(true) do
      found = decide(pages, text:, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_a_splat_caller_stays_untyped
    pages = helper_pages("draw_card(*names)\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(true) do
      found = decide(pages, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def sending_draw_card(call)
    PARCELS.sub("  def index\n    @parcels = Parcel.all\n  end",
                "  def index\n    @parcels = Parcel.all\n    #{call}\n  end")
  end

  def test_with_the_helper_switch_on_a_send_of_the_helper_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("send(:draw_card, params[:view])")

    with_helper_renders(true) do
      found = decide(pages, text:, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_a_public_send_of_the_helper_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("public_send(:draw_card, params[:view])")

    with_helper_renders(true) do
      found = decide(pages, text:, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_a_method_object_of_the_helper_stays_untyped
    pages = helper_pages("draw_card(\"index\")\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }
    text = sending_draw_card("method(:draw_card).call(params[:view])")

    with_helper_renders(true) do
      found = decide(pages, text:, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_a_send_of_the_helper_in_a_template_stays_untyped
    pages = helper_pages("draw_card(\"index\")\nsend(:draw_card, params[:view])\n")
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(true) do
      found = decide(pages, files:)
      assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
  end

  def test_with_the_helper_switch_on_a_literal_of_this_template_still_needs_the_write_first
    text = PARCELS.sub("  def show\n    @parcel = Parcel.find(params[:id])\n  end",
                       "  def show\n    draw_card(\"show\")\n    @parcel = Parcel.find(params[:id])\n  end")
    pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n")]
    files = { "app/helpers/parcel_cards.rb" => CARDS }

    with_helper_renders(true) do
      found = decide(pages, text:, files:)
      assert_match(/renders before ParcelsController#show writes @parcel, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
    end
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
    define_method("test_with_the_helper_switch_on_#{shape.tr(" ", "_")}_stays_untyped") do
      files = { "app/helpers/parcel_cards.rb" => "module ParcelCards\n#{body}end\n" }
      with_helper_renders(true) do
        found = decide(helper_pages(index), files:)
        assert_match(/renders a template the text does not name, #{LEFT}\z/, found.fetch([VIEW, "@parcel"]).last)
      end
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

  def with_early_exit_renders(flag)
    previous = ENV["SIGFACTORY_EARLY_EXIT_RENDERS"]
    flag ? ENV["SIGFACTORY_EARLY_EXIT_RENDERS"] = "1" : ENV.delete("SIGFACTORY_EARLY_EXIT_RENDERS")
    yield
  ensure
    previous.nil? ? ENV.delete("SIGFACTORY_EARLY_EXIT_RENDERS") : ENV["SIGFACTORY_EARLY_EXIT_RENDERS"] = previous
  end

  def test_a_before_action_a_concern_defines_counts_with_the_switch
    with_early_exit_renders(false) do
      assert_equal [nil, "ParcelsController#show can end before it writes @parcel, #{LEFT}"], scoped
    end
    with_early_exit_renders(true) { assert_equal ["::Parcel", nil], scoped }
  end

  # The def must write on every path, and must be the one Ruby found: a
  # conditional write, a place where no def is written, and an earlier def
  # of the name that a later one replaced all keep the variable untyped.
  def test_a_concern_callback_that_may_not_write_keeps_it_untyped
    conditional = SCOPED.sub("Parcel.find(params[:parcel_id])", "Parcel.find(params[:parcel_id]) if params[:parcel_id]")
    replaced = SCOPED.sub("  private\n", "  def find_parcel\n    @parcel = Parcel.find(params[:parcel_id])\n  end\n\n  private\n")
                     .sub("  def find_parcel\n    @parcel = Parcel.find(params[:parcel_id])\n  end\nend", "  def find_parcel\n  end\nend")
    with_early_exit_renders(true) do
      assert_nil scoped(conditional).first
      assert_nil scoped(line: 2).first
      assert_nil scoped(replaced, line: replaced.lines.rindex { _1.include?("def find_parcel") } + 1).first
    end
  end

# SIGFACTORY_HELPER_WRITE_CALLS: a helper that writes the variable keeps
# it untyped on a view only where some call on that view can run the
# writing method.
STAMP = <<~HELPER
  module ParcelStamp
    def as_clerk(parcel)
      @parcel = parcel
      yield
      @parcel = nil
    end

    def stamped(parcel, &block) = as_clerk(parcel, &block)
  end
HELPER

def with_helper_write_calls(flag)
  previous = ENV["SIGFACTORY_HELPER_WRITE_CALLS"]
  flag ? ENV["SIGFACTORY_HELPER_WRITE_CALLS"] = "1" : ENV.delete("SIGFACTORY_HELPER_WRITE_CALLS")
  yield
ensure
  previous.nil? ? ENV.delete("SIGFACTORY_HELPER_WRITE_CALLS") : ENV["SIGFACTORY_HELPER_WRITE_CALLS"] = previous
end

def stamped(other, helper: STAMP, text: PARCELS, extra: [])
  views = %w[::ParcelsController ::CratesController].map { Sigfactory::Facts::View.new(owner: _1, helpers: ["::ParcelStamp"], helper_methods: []) }
  facts = Shop.facts.with(controllers: [*Shop.facts.controllers, controller(text, %w[show index edit update])], views: [*Shop.facts.views, *views])
  pages = [template("app/views/parcels/show.html.erb", "@parcel.weight\n"), template("app/views/crates/index.html.erb", other, owners: ["::CratesController"]), *extra]
  texts = { "app/controllers/parcels_controller.rb" => text, "app/helpers/parcel_stamp.rb" => helper }
  Sigfactory::ViewVariables.decide(texts, facts, pages, [row("::Parcel")], []).to_h { [[_1.owner, _1.name], [_1.type, _1.reason]] }.fetch([VIEW, "@parcel"])
end

def test_a_helper_write_keeps_the_view_variable_untyped_with_the_switch_off
  with_helper_write_calls(false) do
    assert_equal [nil, "the helper ::ParcelStamp writes it on the view, #{LEFT}"], stamped("as_clerk(nil) { }\n")
  end
end

def test_with_the_switch_a_helper_write_that_only_another_view_calls_does_not_count
  with_helper_write_calls(true) do
    assert_equal ["::Parcel", nil], stamped("as_clerk(nil) { }\n")
    assert_equal ["::Parcel", nil], stamped("stamped(nil) { }\n")
    assert_equal ["::Parcel", nil], stamped("1\n")
  end
end

def test_with_the_switch_a_helper_write_some_call_on_the_view_can_run_still_counts
  reason = [nil, "the helper ::ParcelStamp writes it on the view, #{LEFT}"]
  with_helper_write_calls(true) do
    # A call in a template of the view, directly or through another helper.
    assert_equal reason, stamped("1\n", extra: [template("app/views/parcels/edit.html.erb", "as_clerk(nil) { }\n")])
    assert_equal reason, stamped("1\n", extra: [template("app/views/parcels/edit.html.erb", "stamped(nil) { }\n")])
    # A template with no owner, a call on another receiver, a send, and
    # a symbol of the name.
    assert_equal reason, stamped("1\n", extra: [template("app/views/shared/_x.html.erb", "as_clerk(nil) { }\n", owners: [])])
    assert_equal reason, stamped("helpers.as_clerk(nil) { }\n")
    assert_equal reason, stamped("send(params[:m], nil) { }\n")
    assert_equal reason, stamped("1\n", text: PARCELS.sub("  def show\n", "  def show\n    k = :as_clerk\n"))
    # A second def of the name, a route helper name, and a name every object answers.
    assert_equal reason, stamped("1\n", text: PARCELS.sub("  def show\n", "  def as_clerk(x) = x\n\n  def show\n"))
    assert_equal reason, stamped("1\n", helper: STAMP.gsub("as_clerk", "clerk_url"))
    assert_equal reason, stamped("1\n", helper: STAMP.gsub("as_clerk", "display"))
  end
end
  def with_view_stores
    old = ENV["SIGFACTORY_HELPER_VIEW_WRITES"]
    ENV["SIGFACTORY_HELPER_VIEW_WRITES"] = "1"
    yield
  ensure
    ENV["SIGFACTORY_HELPER_VIEW_WRITES"] = old
  end

  def helper_source(body)
    "module ParcelStamp\n  def stamp\n    #{body}\n  end\nend\n"
  end

  def test_view_stores_require_every_value
    off = [nil, "the helper ::ParcelStamp writes it on the view, #{LEFT}"]
    assert_equal off, stamped("stamp", helper: helper_source("@parcel = 1"))
    with_view_stores do
      assert_equal ["::Integer | ::Parcel", nil], stamped("stamp", helper: helper_source("@parcel = 1"))
      [STAMP, helper_source("@parcel = nil"), helper_source("@parcel = value"),
       helper_source("@parcel = 1; @parcel = []"), helper_source("@parcel ||= 1"),
       helper_source("@parcel = 1") + "class Clerk; include ParcelStamp; end",
       helper_source("@parcel = 1") + "module ParcelStamp; end"].each do |source|
        assert_equal off, stamped("stamp", helper: source)
      end
      %w[instance_variable_set(key,1) send(key,1) method(key).call(1) instance_eval(code)].each do |call|
        assert_equal off, stamped(call, helper: helper_source("@parcel = 1"))
      end
    end
  end

  def test_view_stores_keep_the_union_in_any_order
    with_view_stores do
      Hegel.test(test_cases: 20, seed: 71) do |tc|
        types = { "1" => "::Integer", '"north"' => "::String", ":small" => "::Symbol" }
        values = tc.draw(arrays(sampled_from(types.keys), min_size: 1, max_size: 4))
        expected = ["::Parcel", *values.map { types.fetch(_1) }].uniq.sort.join(" | ")
        [values, values.reverse].each do |order|
          body = order.map { "@parcel = #{_1}" }.join("\n")
          assert_equal [expected, nil], stamped("stamp", helper: helper_source(body))
        end
      end
    end
  end
  def compiled_page(value = '"West"')
    template("app/views/parcels/show.html.erb", "@heading = #{value}; @output_buffer.append=( @heading ); @output_buffer")
  end

  def test_page_store_requires_the_whole_print_sequence
    Hegel.test(test_cases: 20, seed: 31) do |tc|
      literals = { '"West"' => "::String", "1" => "::Integer", ":label" => "::Symbol" }
      literal = tc.draw(sampled_from(literals.keys))
      page = compiled_page(literal)
      markup = "@output_buffer.safe_append='abc'.freeze; " * tc.draw(integers(min_value: 0, max_value: 5))
      code = page.code.sub("@output_buffer.append", "#{markup}@output_buffer.append")
      assert_equal ["@heading", 1, literals.fetch(literal)], Sigfactory::ViewVariables.page_store(page.with(code: code))
      assert_nil Sigfactory::ViewVariables.page_store(page.with(code: "@heading; #{code}"))
    end
  end

  def test_page_store_exclusions
    page = compiled_page
    [page.with(owners: []), page.with(owners: ["::Left", "::Right"]),
     page.with(path: "app/views/parcels/_show.html.erb"), page.with(path: "app/views/layouts/show.html.erb"),
     page.with(handler: "slim"), page.with(code: nil), compiled_page("nil"), compiled_page("unknown"),
     compiled_page("1 if ready"), compiled_page("1; @heading = 2"),
     page.with(code: page.code.gsub("@heading", "@output_buffer"))].each do |other|
      assert_nil Sigfactory::ViewVariables.page_store(other)
    end
  end

  def test_only_checked_page_writes
    previous = ENV["SIGFACTORY_TEMPLATE_WRITES"]
    ENV["SIGFACTORY_TEMPLATE_WRITES"] = "1"
    page = compiled_page
    entry = Sigfactory::Results::Assignment.new(path: "#{page.path}.rb", line: 1, owner: VIEW, name: "@heading",
                                                type: "::String", within: "template", singleton: false, input: nil, built: false)
    run = lambda do |enabled, pages, stores|
      info = facts([]).with(templates: pages, check_templates: enabled)
      Sigfactory::ViewVariables.decide({}, info, pages, [], stores).find { _1.name == "@heading" }.type
    end
    assert_equal "::String", run.call(true, [page], [entry])
    assert_nil run.call(false, [page], [entry])
    assert_nil run.call(true, [page], [])
    assert_nil run.call(true, [page], [entry.with(type: "untyped")])
    assert_nil run.call(true, [page], [entry.with(owner: "::Other")])
    assert_nil run.call(true, [page, page.with(path: "app/views/parcels/_badge.html.erb")], [entry])
    assert_nil run.call(true, [page, page.with(path: "other.slim", code: nil, unread: "unknown")], [entry])
  ensure
    ENV["SIGFACTORY_TEMPLATE_WRITES"] = previous
  end

  def shared_page(body, enabled: true, child_type: "::Box", extra: "", parent: "")
    previous = ENV["SIGFACTORY_SHARED_VIEW_VARIABLES"]
    ENV["SIGFACTORY_SHARED_VIEW_VARIABLES"] = enabled ? "1" : "0"
    text = "class ParcelsController < ApplicationController\n def show; @parcel = Parcel.new; end\n #{parent}\nend"
    child = "class CratesController < ParcelsController\n def show; #{body}; end\n #{extra}\nend"
    path = "app/controllers/crates_controller.rb"
    base = controller(text, parent.empty? ? ["show"] : %w[show update], [])
    places = base.defined.merge("show" => Sigfactory::Facts::Place.new(path: path, line: 2))
    host = base.with(name: "::CratesController", defined: places)
    data = facts([base, host])
    data = data.with(views: data.views + [Sigfactory::Facts::View.new(owner: host.name, helpers: [], helper_methods: [])])
    page = template("app/views/parcels/show.html.erb", "@parcel")
    texts = { "app/controllers/parcels_controller.rb" => text, path => child }
    rows = [row("::Parcel"), row(child_type, owner: host.name)]
    Sigfactory::ViewVariables.decide(texts, data, [page], rows, []).fetch(0)
  ensure
    ENV["SIGFACTORY_SHARED_VIEW_VARIABLES"] = previous
  end

  def test_shared_page_requires_a_write_on_every_receiver
    write = "@parcel = Box.new"
    assert_match(/runs the action show too/, shared_page(write, enabled: false).reason)
    assert_equal "::Box | ::Parcel", shared_page(write).type
    assert_nil shared_page(write, child_type: nil).type
    assert_nil shared_page(write, extra: "private; def preview; render :show; end").type
    assert_nil shared_page(write, parent: "def update; render :show; end").type
    assert_equal "::Box | ::Parcel", shared_page(write, parent: "def update; @parcel = Parcel.new; render :show; end").type
    ["nil", "return if ready; #{write}", "#{write} if ready", "render :show; #{write}", "#{write}; render target"].each do |body|
      assert_nil shared_page(body).type, body
    end
  end

  def test_an_inherited_render_needs_the_store_first_in_both_actions
    Hegel.test(test_cases: 16, seed: 305) do |tc|
      early = tc.draw(booleans)
      skips = tc.draw(booleans)
      write = "@parcel = Parcel.new"
      update = early ? "render :show; #{write}" : "#{write}; render :show"
      child = skips ? "return if closed?; @parcel = Box.new" : "@parcel = Box.new"
      result = shared_page(child, parent: "def update; #{update}; end")
      assert_equal !early && !skips, result.type == "::Box | ::Parcel"
    end
  end
end
