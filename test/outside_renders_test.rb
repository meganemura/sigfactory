# frozen_string_literal: true

require "test_helper"
require "sigfactory/outside_renders"

# Which renders something other than self runs, and whether a text hands a
# controller's class on.
class OutsideRendersTest < Minitest::Test
  OUTSIDE = Sigfactory::OutsideRenders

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
