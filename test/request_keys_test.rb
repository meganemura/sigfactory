# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/renamed"

# Which reads of `params` in a controller take a key of the request and run
# nothing by it.
class RequestKeysTest < Minitest::Test
  READ = "class ShelvesController < ApplicationController\n  def index = params[:include].to_s\nend\n"

  def test_a_read_of_the_request_runs_nothing
    assert_equal ["params[:include]"], reads(READ)
    assert_equal ["params[\"extend\"]"], reads("class ShelvesController < ActionController::API\n  def index = (1 if params[\"extend\"])\nend\n")
    ["class Shelf\n  def index = params[:include]\nend", "class ShelvesController < Shelf\n  def index = params[:include]\nend", "module Shelves\n  def index = params[:include]\nend", READ.sub("params[", "kept.params["), READ.sub("params[", "params(1)["),
     READ.sub(":include", "name"), READ.sub(":include", ":include, :extend"), READ.sub("params[:include]", "shelf.then { params[:include] }"), READ.sub("def index =", "def self.index ="), READ.sub("index = ", "index(params) = "),
     READ.sub("  def index = params[:include].to_s", "  params[:include]")].each { |text| assert_empty reads(text), text }
  end

  def test_a_text_that_gives_a_controller_other_params
    ["class ApplicationController < ActionController::Base\n  def params = HOW\nend", "module Shelved\n  def params = HOW\nend", "class ShelvesController\n  attr_reader :params\nend", "class ShelvesController\n  attr_reader :size,\n    :params\nend",
     "class ActionController::Base\n  alias params size\nend", "ShelvesController.class_eval { def params = HOW }", "ShelvesController.class_eval(<<~CODE)\n  def params = HOW\nCODE", "ShelvesController.define_method(:params) { HOW }", "ShelvesController.send(:define_method, \"params\") { HOW }",
     "class Kit\n  def go(on) = on.class_eval { def params = HOW }\nend", "class Kit\n  MADE = proc { def params = HOW }\nend", "class Kit\n  MADE = -> { def params = HOW }\nend", "class BooksController < Kit\nend", "class ShelvesController\n  def go = self.params = HOW\nend",
     "controller.params ||= HOW", "self.params, size = HOW, 1", "on.public_send(:params=, HOW)", "@_params = HOW", "ActionController::Parameters.prepend(Kit)", "class ActionController::Parameters\n  def [](name) = name\nend", "def params = HOW", "def params("].each do |text|
      assert_empty reads(READ, text), text
    end
  end

  def test_params_of_another_class_or_of_a_test
    ["class Search\n  attr_reader :params\n  def initialize(params) = @params = params\nend", "Search = Struct.new(:params)", "def go\n  params = { size: 1 }\n  params = params.merge(a: 1) if params == 1\nend", "RSpec.describe Shelf do\n  let(:params) { { size: 1 } }\n  def params = 1\nend",
     "get :index, params: { size: 1 }", "ActionController::Parameters.new(size: 1).permit(:size)", "class BooksController < Admin::BaseController\n  helper_method :size\n  def go = Search.new(params, 1)\nend", "class Api::BooksController < Api::Base\nend", "params => { size: }"].each do |text|
      assert_equal ["params[:include]"], reads(READ, text), text
    end
  end

  # Most apps read the request in a template, which gives a controller nothing.
  def test_a_template_that_reads_the_params
    { "a.html.erb" => "<% if params[:q].present? %>\n  <p><%= params[:q] %></p>\n<% end %>", "a.html.slim" => "p = params[:q]\n- if params[:page]\n  a href=\"x\" more", "a.md" => "Send `params` along." }.each do |path, text|
      assert_equal ["params[:include]"], reads(READ, text, path), text
    end
    { "a.html.erb" => "<% controller.class_eval { def params = HOW } %>", "a.html.slim" => "- controller.define_singleton_method(:params) { HOW }\n  a href=\"x\" more <", "b.html.slim" => "- controller.class.attr_reader :size,\n  :params\n<a" }.each do |path, text|
      assert_empty reads(READ, text, path), text
    end
  end

  def test_the_other_reads_open_their_text
    open = ->(text) { Sigfactory::Renamed.new({ "a.rb" => text }).plain({ "a.rb" => text }).fetch("a.rb") != text }
    refute open.(READ)
    [READ.sub("params[", "HOW["), "#{READ}HOW[:include]\n", "#{READ}module Kit\n  def params = HOW\nend\n"].each { |text| assert open.(text), text }
  end

  private

  def reads(text, other = "", at = "b.rb") = Sigfactory::RequestKeys.new({ "a.rb" => text, at => other }).reads(Prism.parse(text).value).map(&:slice)
end
