# frozen_string_literal: true

require "test_helper"
require "sigfactory/outside_renders"

# Which renders something other than self runs, and whether a text hands a
# controller's class on.
class OutsideRendersTest < Minitest::Test
  OUTSIDE = Sigfactory::OutsideRenders

  def test_a_service_may_hold_the_renderer_it_was_given
    ["page", "page = nil", "page:", "page: nil", "other, page"].product(["render(name)", "render_to_string(name)"], ["@r", "@source"]).each do |param, call, var|
      text = "class Service; def initialize(#{param}) = #{var} = page; def go(name) = #{var}.#{call}; end"
      assert_equal [true], OUTSIDE.scan(text).map(&:named), text
      fixed = text.sub("= page;", "= Markdown.new;")
      assert_equal [false], OUTSIDE.scan(fixed).map(&:named), fixed
    end
    text = "class One; def initialize(r) = @r = r; end; class Two; def go(name) = @r.render(name); end"
    assert_equal [false], OUTSIDE.scan(text).map(&:named)
  end

  def test_a_renderer_can_reach_the_receiver_through_a_local_or_branch
    writes = ["@r = (page)", "@r = ((page))", "@r = page.itself", "copy = page; @r = copy",
              "@r = page || fallback", "@r = ready ? page : other", "@r ||= page", "@r, @other = page, nil"]
    writes.product(["(@r)", "@r.itself", "r", "self.r", "(local = @r; local)"]).each do |write, receiver|
      text = "class Service; attr_reader :r; def initialize(page); #{write}; end; def go(name) = #{receiver}.render(name); end"
      assert_equal [true], OUTSIDE.scan(text).map(&:named), text
      fixed = text.sub(write, "@r = Markdown.new")
      assert_equal [false], OUTSIDE.scan(fixed).map(&:named), fixed
    end
  end

  def test_a_reader_need_not_have_the_stored_renderers_name
    ["@engine", "(@engine)", "@engine.itself", "if ready; @engine; end", "true ? @engine : nil"].product(
      ["renderer", "self.renderer", "renderer.itself", "(r = renderer; r)"]
    ).each do |value, receiver|
      text = "class Maker; def initialize(page) = @engine = page; def renderer = #{value}; def go = #{receiver}.render(name); end"
      assert_equal [true], OUTSIDE.scan(text).map(&:named), text
      assert_equal [false], OUTSIDE.scan(text.sub("= page;", "= Markdown.new;")).map(&:named), text
    end
  end

  def test_a_parent_in_another_file_can_store_the_renderer
    ["Holder", "::Holder", "Outer::Holder", "Middle"].product(["renderer", "self.renderer", "@engine", "(@engine)", "@engine.itself"]).each do |parent, receiver|
      text = "class Maker < #{parent}; def renderer = @engine; def go = #{receiver}.render(name); end"
      base = "class Holder; def initialize(page) = @engine = page; end"
      files = [text, "class Middle < Holder; end", base]
      assert_equal [true], OUTSIDE.scan(text, OUTSIDE.stored_in(files)).map(&:named), text
      assert_equal [false], OUTSIDE.scan(text, OUTSIDE.stored_in(files.map { _1.sub('= page;', '= Markdown.new;') })).map(&:named), text
    end
  end

  def test_a_receiver_that_the_words_around_call_a_controller
    {
      "HeldController.render(:show)" => [false, true],
      "ActionController::Base.render(template: \"held/show\")" => [false, true],
      "def run = HeldController.renderer.new.then { |one| one.render(:show) }" => [false, true],
      "def run = HeldController.renderer.then { it.render(:show) }" => [false, true],
      "name.constantize.render(:show)" => [false, true],
      "helpers.render(template: \"held/show\")" => [false, true],
      "HeldController.send(:render, :show)" => [true, true],
      "HeldController.then(&:render)" => [true, true],
      "delegate :render, to: :page" => [true, true],
      "one.render(:show)" => [false, false],
      "def run(one) = one.render(:show)" => [false, false],
      "markdown.render(text)" => [false, false]
    }.each { |text, said| assert_equal [said], OUTSIDE.scan(text).map { [_1.sent, _1.named] }, text }
    ["render(:show)", "self.render(:show)", "one.renders", "alias draw render"].each { |text| assert_empty OUTSIDE.scan(text), text }
  end

  def test_a_class_that_a_text_hands_on
    ["More.new(HeldController)", "PAGE = HeldController", "def page = HeldController", "@page = HeldController.new", "More.page = HeldController.renderer",
     "{ page: HeldController }", "[HeldController]", "[HeldController].each { |one| More.page = one }", "[HeldController].each { |one| one.then { More.page = _1 } }",
     "page ||= ActionController::Base", "HeldController.tap { More.page = _1 }"].each { |text| assert OUTSIDE.hands_on?(text), text }
    ["class HeldController < ActionController::Base\nend", "ActionController::Base.helpers.tag", "rescue_from ActionController::RoutingError, with: :gone",
     "begin; run; rescue HeldController; end", "HeldController.include Zoned\nrun", "ActionMailer::Base.delivery_method ||= :smtp", "one.is_a?(HeldController)",
     "old, HeldController.asset_host = HeldController.asset_host, host", "[HeldController].each do |one|\n  one.include Zoned\n  one.before_action :gate\nend",
     "allow(HeldMailer).to receive(:hello)"].each { |text| refute OUTSIDE.hands_on?(text), text }
  end

  def test_the_names_that_move_a_controllers_pages
    ["def self.local_prefixes = [\"held\"]", "def _prefixes = []", "render(:show, prefixes: [\"held\"])", "lookup_context.prefixes << \"held\""].each { |text| assert OUTSIDE.moves_pages?(text), text }
    ["prefixes = []", "path.prefixes"].each { |text| refute OUTSIDE.moves_pages?(text), text }
  end
end
