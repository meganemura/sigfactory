# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/view_answers"

# What a method type says a delegate returns, which hands on arguments that
# the delegate's own signature does not show.
class ViewAnswersTest < Minitest::Test
  V = Sigfactory::ViewAnswers

  def test_overloads_that_return_one_type_give_it_for_every_call
    assert_equal ["::String", nil], of("(?untyped name) ?{ () -> untyped } -> ::String")
    assert_equal ["::String", nil], of("(::Integer) -> ::String | (*untyped, **untyped) -> ::String")
    assert_equal ["::String | nil", nil], of("(untyped) -> ::String | nil")
  end

  def test_a_call_with_no_argument_has_the_type_of_its_own_overload
    tag = "() -> ::TagBuilder | (::String | ::Symbol name, ?untyped options) -> ::SafeBuffer | (?untyped name) -> untyped"
    assert_equal [nil, "::TagBuilder"], of(tag)
    assert_equal [nil, "::TagBuilder"], of("() ?{ (?) -> untyped } -> ::TagBuilder | (untyped) -> untyped")
  end

  def test_what_the_text_does_not_settle_gives_nothing
    assert_nil of("(untyped) -> untyped")
    assert_nil of("(::Integer) -> ::String | (untyped) -> ::Symbol")
    # The type speaks of the object that is asked, or of the call.
    assert_nil of("() -> self")
    assert_nil of("[T] () { () -> T } -> T")
    assert_nil of("() -> void")
    # An overload ahead of it may take the call with no argument.
    assert_nil of("(?untyped name) -> untyped | () -> ::TagBuilder")
    # The block is one it must have.
    assert_nil of("() { () -> untyped } -> ::TagBuilder | (untyped) -> untyped")
  end

  def test_a_name_that_holds_a_word_of_rbs_is_a_name
    assert_equal ["::Lib::void_like", nil], of("() -> ::Lib::void_like")
  end

  def test_a_module_that_statements_mix_in_is_held
    ["", "class Mailer < Base\n  helper RowHelper, OtherHelper\nend\n", "module Rows::RowHelper\n  def row = 1\nend\n",
     "class RowTest\n  include RowHelper, Kernel\nend\n", "class RowHelperTest < Base\nend\n", "# RowHelper\n", "x = Rows::RowHelper::Row\n"].each do |text|
      assert_equal Set["Rows::RowHelper"], V.held(["Rows::RowHelper"], [text]), text
    end
  end

  def test_a_module_that_a_text_hands_on_is_not_held
    ["cart.extend(RowHelper)\n", "class Cart\n  extend RowHelper\nend\n", "class Cart\n  class << self\n    include RowHelper\n  end\nend\n", "Cart.include(RowHelper)\n",
     "Class.new { include RowHelper }\n", "class Cart\n  include(*[RowHelper])\nend\n", "class Cart\n  def lend = include(RowHelper)\nend\n", "x = \"Rows::RowHelper\".constantize\n",
     "x = Object.const_get(:RowHelper)\n", "Other = RowHelper\n", "RowHelper.then { cart.extend(_1) }\n", "cart.extend(Mailer._helpers)\n", "class Cart\n  include RowHelper if odd\n  def (\n",
     "class Cart\n  include RowHelper.dup\nend\n"].each do |text|
      assert_empty V.held(["Rows::RowHelper"], ["", text]), text
    end
  end

  def test_the_views_of_the_shop_answer_for_a_helper
    writer = Sigfactory::Signatures::Writer.new(Shop.facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped)
    answers = lambda do |name, held = Set["ReceiptsHelper"]|
      writer.view_answers(name, held)[["::ReceiptsHelper", name]]&.then { [_1.home, _1.type, _1.bare] }
    end
    assert_includes writer.view_modules, "ReceiptsHelper"
    assert_equal [nil, "::ActiveSupport::SafeBuffer", nil], answers.("link_to")
    assert_equal [nil, nil, "::ActionView::Helpers::TagHelper::TagBuilder"], answers.("tag")
    assert_equal [nil, "::String", nil], answers.("order_url")
    assert_equal ["::MoneyHelper", nil, nil], answers.("amount")
    # Its own def, one that helper_method writes, one with no type, one that
    # nothing answers, and a module that a text hands on.
    ["total_line", "store_name", "url_for", "nothing"].each { assert_nil answers.(_1), _1 }
    assert_nil answers.("link_to", Set[])
  end

  # Turbo's helpers include TagHelper, so the views of an app with Turbo mix
  # it in once more, ahead of the one every view has.
  def test_a_helper_of_rails_that_a_view_mixes_in_again_gives_what_it_gave
    of_rails = "ActionView::Helpers::TagHelper"
    views = lambda do |modules|
      facts = Shop.facts.with(views: Shop.facts.views.map { _1.with(helpers: _1.helpers + modules) })
      writer = Sigfactory::Signatures::Writer.new(facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped)
      ->(name) { writer.view_answers(name, Set["ReceiptsHelper"])[["::ReceiptsHelper", name]]&.then { [_1.home, _1.type, _1.bare] } }
    end
    again = views.([of_rails])
    assert_equal [nil, nil, "::#{of_rails}::TagBuilder"], again.("tag")
    assert_equal [nil, "::ActiveSupport::SafeBuffer", nil], again.("content_tag")
  end

  private

  def of(text) = V.of(text)&.then { [_1.type, _1.bare] }
end
