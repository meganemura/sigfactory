# frozen_string_literal: true

require "test_helper"
require "active_support"
require "active_support/inflector"
require "sigfactory/reflect"

# A local of a render comes ahead of every method of the view, so a bare
# name in a partial with no strict locals is the method only where no
# render can hand on a local of that name.
class HandedLocalsTest < Minitest::Test
  Handed = Sigfactory::HandedLocals

  def handed(text, name = "session", partial: "row", folder: "orders")
    Handed.new([Ripper.sexp(text) || flunk(text)]).to?(partial, folder, name)
  end

  def test_a_name_the_text_can_hand_on_is_a_local
    [
      %(render "row", session: order),
      %(render partial: "row", locals: { session: order }),
      %(render partial: "row", locals: { :session => order }),
      %(render partial: "row", locals: { "session" => order }),
      %(render partial: "row", locals: { "session": order }),
      %(render partial: "row", collection: orders, as: :session),
      %(def show = row_of(session: order)),
      %(handed = {}\nhanded[:session] = order\nrender("row", handed)),
      %(render "row", %i[session flash].to_h { [_1, order] }),
      %(render "row", %w[session flash].to_h { [_1.to_sym, order] }),
      %q(render "row", { :"sess\x69on" => order }),
      %q(render "row", "sess\u0069on": order),
      %q(render "row", "sess\x69on" => order),
      %(render "row", ("sess" + "ion").to_sym => order),
      %(render "orders/row", kind.to_sym => order),
      %(render "row", options),
      %(render "row", **options),
      %(render "row", "\#{kind}": order),
      %(render(*given)),
      %(def row_of(...) = render(...)),
      %(render partial: "row", locals: options),
      %(render partial: "row", locals: { order: order }.merge(options)),
      %(render partial: name, locals: { kind => order }),
      %(options = { partial: "row" }\noptions[:locals] = { kind => order }\nrender(options)),
      %(ApplicationController.renderer.render("row", options)),
      %(ApplicationController.render "row", options),
      %(send(:render, "row", options)),
      %(class Page\n  def render(name, given) = super\nend),
      %(turbo_stream.replace("row", partial: "row", locals: options)),
      %(class Row\n  def call = render("row", { session: order })\nend),
      %(class Row\n  has_rows locals: { session: 1 }\nend),
      %(class Row\n  has_rows { render "row", session: 1 }\nend),
      %(alias show render),
      %(public_send("render", "row", options))
    ].each { |text| assert handed(text), text }
  end

  def test_every_option_that_names_a_local_counts_also_with_a_computed_value
    [
      %(render partial: "row", object: order, as: ("sess" + "ion").to_sym),
      %(render partial: "row", collection: orders, as: kind),
      %(render partial: "row", collection: orders, as: "\#{kind}"),
      %(render partial: "row", collection: orders, :as => kind),
      %q(render partial: "row", object: order, as: :"sess\x69on"),
      %(render partial: "cart", layout: "row", collection: orders, as: kind),
      %(render partial: "cart", spacer_template: "row", locals: options),
      %(render layout: "row", locals: options),
      %(render partial: "row", kind => order),
      %q(render partial: "row", "lo\x63als": options),
      %q(render partial: "r\x6fw", locals: options),
      %(options = { partial: "row", object: order }\noptions[:as] = kind\nrender(options)),
      %(render(options.merge(as: kind))),
      %(render(options)),
      %(render orders),
      %(render name, order: order),
      %(render(row, {})),
      %(render @orders),
      %(render(shop.orders.recent)),
      %(render(**options)),
      %(render(kind ? options : "row")),
      %(render partial: "cart", object: order, **Hash[("a" + "s").to_sym, kind]),
      %(render partial: "cart", **{ as: kind }),
      %(turbo_stream.replace("cart", partial: "cart", **options)),
      %(json.partial! "row", options),
      %(json.partial! partial: "row", **options),
      %(json.partial! "row", session: order),
      %(json.rows orders, partial: "row", as: kind)
    ].each { |text| assert handed(text), text }
    [
      %(render partial: "cart", object: order, as: kind),
      %(render partial: "row", object: order, as: :order),
      %(render partial: "row", object: order, as: nil),
      %(json.partial! "cart", options)
    ].each { |text| refute handed(text), text }
  end

  def test_the_layout_of_a_partial_gets_the_name_of_its_object_and_a_collection_gets_two_more
    [
      %(render partial: "orders/session", object: order, layout: "row"),
      %(render partial: order, layout: "row"),
      %(render partial: name, collection: orders, layout: "row")
    ].each { |text| assert handed(text), text }
    refute handed(%(render partial: "orders/session", layout: "row"))
    %w[session_counter session_iteration].each do |name|
      assert handed(%(render partial: "row", collection: orders, as: :session), name)
      assert handed(%(render partial: "session", collection: orders), name, partial: "session")
      refute handed(%(render "session"), name, partial: "session")
    end
  end

  def test_a_name_no_render_can_hand_on_stays_a_method
    [
      %(render "row", order: session),
      %(session[:cart] = order),
      %(render "row", session_id: 1),
      %(render "cart", options),
      %(render partial: "cart", locals: options),
      %(render(kind ? "row" : "cart")),
      %(render :show),
      %(render "rows/\#{kind}"),
      %(render kind ? "cart" : :row, order: order),
      %(rows = { kind => order }),
      %(puts "a session of the shop"),
      %(class Row\n  helper_method :session, :flash\nend),
      %(class Row\n  helper_method(*%i[session flash])\nend),
      %(module Rows\n  extend ActiveSupport::Concern\n  included do\n    helper_method :session\n  end\nend)
    ].each { |text| refute handed(text), text }
  end

  def test_the_partials_own_name_is_a_local_where_a_render_passes_one
    [
      %(render partial: "orders/flash", object: order),
      %(render partial: "flash", collection: orders),
      %(render layout: "flash", collection: orders, partial: "row"),
      %(render partial: name, object: order),
      %(render({ object: order }.merge(partial: "flash"))),
      %(render(object: order, **options)),
      %(class Order\n  def to_partial_path = "orders/flash"\nend)
    ].each { |text| assert handed(text, "flash", partial: "flash"), text }
    [%(render "flash"), %(render partial: "row", object: order)].each { |text| refute handed(text, "flash", partial: "flash"), text }
    assert handed("", "order", partial: "order"), "orders/_order is the partial of an order"
  end

  # Each partial, how the page renders it, and whether its own local comes
  # ahead of the view's method. The order has a total, and none of the
  # methods returns an order.
  PARTIALS = {
    "session" => [%(render "session", session: @order), true],
    "heading" => [%(render "heading", heading: @order), true],
    "params" => [%(render partial: "orders/params", object: @order), true],
    "amount" => [%(render partial: "orders/amount", collection: [@order], as: :amount), true],
    "greeting" => [%(render "greeting"), false],
    "title" => [%(render "title"), false]
  }.freeze

  def test_the_check_reads_such_a_local_as_untyped_and_any_other_name_as_the_method
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      write = lambda do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      write.("app/controllers/application_controller.rb", "class ApplicationController < ActionController::Base\nend\n")
      write.("app/controllers/orders_controller.rb", "class OrdersController < ApplicationController\n  def show = @order = Order.find(params[:id])\nend\n")
      write.("app/helpers/heading_helper.rb", "module HeadingHelper\n  def heading = \"Orders\"\n  def title = \"Order\"\n  def greeting = \"Hello\"\n  def amount(order) = order.total\nend\n")
      PARTIALS.each_key { write.("app/views/orders/_#{_1}.html.erb", "<%= #{_1}.total.cents %>\n") }
      write.("app/views/orders/show.html.erb", PARTIALS.each_value.map { "<%= #{_1.first} %>\n" }.join)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = true\nSigfactory.infer_types = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      reported = out.lines.filter_map { _1[%r{\Aapp/views/orders/_(\w+)}, 1] }.uniq.sort
      assert_equal PARTIALS.reject { _2.last }.keys.sort, reported, out + err
    end
  end
end
