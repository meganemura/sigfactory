# frozen_string_literal: true

require "open3"
require "fileutils"
require_relative "test_helper"

class RequestCallsTest < Minitest::Test
  C = Sigfactory::RequestCalls

  def found(text) = C.of("app/controllers/orders_controller.rb", text).map { "#{_1.line}:#{_1.column} #{_1.key} #{_1.name}" }

  def test_a_call_of_a_strings_method_on_a_value_is_found
    assert_equal ["1:14 page to_i"], found("params[:page].to_i")
    assert_equal ["1:12 q gsub"], found("params[:q]&.gsub(/x/, \"\")")
    assert_equal ["1:21 q strip"], found("params[\"q\"].presence.strip")
    assert_equal ["2:13 q strip"], found("def note\n  params[:q].strip.downcase\nend")
  end

  def test_no_other_call_is
    ["params[:q].to_s.strip", "params[:q].present?", "params[:q] == \"a\"", "params[:q].split", "params[:q].size", "params[:q].reverse", "params[:order][:note].strip",
     "params.require(:order).permit(:note)", "params.expect(:q).strip", "order[:q].strip", "params[key].strip", "(params[:q] || \"\").strip",
     "params[:q].strip rescue nil", "begin\n  params[:q].strip\nrescue NoMethodError\n  nil\nend", "def note\n  params[:q].strip\nrescue\n  nil\nend"].each do |text|
      assert_empty found(text), text
    end
  end

  ORDERS = "app/controllers/orders_controller.rb"
  BASE = "app/controllers/application_controller.rb"
  ACTION = "def show = render(plain: params[:q].strip)"

  # Whether the last `params[:q]` with a call of a String's method in an
  # action stays a finding, with these lines in its class, in the class above,
  # or in other files.
  def open?(action = ACTION, above: "", files: {})
    texts = { BASE => "class ApplicationController < ActionController::Base\n#{above}\nend", ORDERS => "class OrdersController < ApplicationController\n#{action}\nend" }.merge(files)
    call = C.of(ORDERS, texts.fetch(ORDERS)).reverse.find { _1.key == "q" }
    refute_nil call, action
    Sigfactory::RequestGuards.new(texts).open?(call.path, call.line, call.column, "q")
  end

  def test_a_plain_call_is_open
    assert open?
    ["head(:bad_request) if params[:size].is_a?(String)", "@tab = params[:tab]", "session[:at] = request.url if request.get?", "return unless params[:q]",
     "return if params[:q].blank?", "return unless params.key?(:q)", "params[:q]&.upcase", "params.permit(:page, :size)", "params.require(:order)[:note]", "params.expect(order: [:q])",
     "@agent = request.env[\"HTTP_USER_AGENT\"]", "request.headers[\"X-Shop\"]", "Order.transaction { params[:size] }"].each do |line|
      assert open?("before_action :ready\n#{ACTION}\ndef ready\n  #{line}\nend"), line
    end
    assert open?("def show\n  respond_to { |format| format.html { params[:q].strip } }\nend")
  end

  def test_a_look_at_the_value_closes_it
    ["head(400) unless params[:q].is_a?(String)", "head(400) if Array === params[:q]", "case params[:q]\nwhen String then 1\nend", "params.expect(:q)", "params.expect(:page, :q)",
     "params.permit(:q)", "params.values_at(:q)", "params.slice(:q)", "params.delete(:q)", "head(400) unless LIST.include?(params[:q])",
     "head(400) unless params[:q].in?(LIST)", "head(400) unless params[:q] == \"a\"", "head(400) unless params[:q].to_s.match?(/a/)", "check(params[:q])", "q = params[:q]",
     "params[:q] = params[:q].to_s", "params[key]", "head(400) unless request.params[:q].is_a?(String)", "head(400) unless LIST.include?(request.query_parameters[:q])",
     "request.query_parameters.fetch(name)", "head(400) if request.query_string.include?(\"[\")", "head(400) if request.fullpath.include?(\"[\")", "head(400) if request.env[\"QUERY_STRING\"]",
     "params.each { |_, one| check(one) }", "head(400) if params.values.any? { |one| one.class == Array }", "head(400) unless Flat.flat?(params)", "head(400) unless Flat.flat?(params: params)",
     "head(400) unless Flat.flat?(params.to_unsafe_h)", "head(400) unless Flat.new(self).flat?", "head(400) unless Flat.flat?(request)", "one = params", "send(:params)", "method(:params)"].each do |line|
      refute open?("before_action :ready\n#{ACTION}\ndef ready\n  #{line}\nend"), line
      refute open?(above: "before_action { #{line} }"), line
    end
    refute open?(files: { "app/controllers/concerns/sized.rb" => "module Sized\n  def ready = params.expect(:q)\nend", ORDERS => "class OrdersController < ApplicationController\n  include Sized\n#{ACTION}\nend" })
    assert open?(files: { "app/controllers/concerns/sized.rb" => "module Sized\n  def ready = params.expect(:q)\nend" })
    refute open?(files: { "app/controllers/carts_controller.rb" => "class CartsController < OrdersController\n  before_action { params.expect(:q) }\nend" })
    refute open?(files: { "app/services/flat.rb" => "class Flat\n  def self.before(one) = one.params[:q].is_a?(String)\nend", ORDERS => "class OrdersController < ApplicationController\n  before_action Flat\n#{ACTION}\nend" })
  end

  def test_what_may_take_the_error_around_the_call_closes_it
    ["def show\n  suppress(NoMethodError) { params[:q].strip }\nend", "def show\n  params[:q].strip\nensure\n  return head(400)\nend", "def show\n  Quiet.run { params[:q].strip }\nend",
     "def show\n  @one = -> { params[:q].strip }\nend", "def show\n  note\nrescue NoMethodError\n  head(400)\nend\nprivate\ndef note = params[:q].strip",
     "def show\n  note rescue nil\nend\ndef note = params[:q].strip", "def show\n  send(:note)\nrescue\n  nil\nend\ndef note = params[:q].strip",
     "before_action :ready\n#{ACTION}\ndef ready = (head(400) unless day?)\ndef day?\n  params[:q].to_date\n  true\nrescue\n  false\nend",
     "def show = head(200)\nprivate\ndef note = params[:q].strip", "helper_method :note\ndef note = params[:q].strip"].each { |text| refute open?(text), text }
    ["def show\n  params[:q].strip\nensure\n  @done = true\nend",
     "def show\n  note\nend\nprivate\ndef note = params[:q].strip"].each { |text| assert open?(text), text }
  end

  def test_what_may_take_the_error_around_every_action_closes_it
    ["rescue_from NoMethodError, with: :bad", "rescue_from StandardError", "rescue_from ::Exception do\nend", "rescue_from(*ERRORS)", "def guard\n  yield\nrescue\n  head 400\nend",
     "def guard\n  yield\nrescue ActiveRecord::RecordNotFound, StandardError\n  head 400\nend", "def guard(&action)\n  action.call\nrescue NoMethodError\n  head 400\nend",
     "def guard(&)\n  Quiet.run(&)\nend", "def process_action(*)\n  super\nrescue StandardError\n  head 400\nend", "around_action do |_, action|\n  action.call\nrescue NoMethodError\n  head 400\nend",
     "around_action { |_, action| suppress(NoMethodError) { action.call } }"].each { |text| refute open?(above: text), text }
    ["rescue_from ActiveRecord::RecordNotFound, with: :missing", "def guard\n  yield\nrescue ActiveRecord::RecordNotFound\n  head 404\nend", "def guard(&)\n  Time.use_zone(\"UTC\", &)\nend",
     "around_action { |_, action| I18n.with_locale(:en) { action.call } }"].each { |text| assert open?(above: text), text }
  end

  def test_what_stands_around_the_app_closes_it
    rack = "class Quiet\n  def initialize(app) = @app = app\n  def call(env)\n    %s\n  end\nend"
    { "config/initializers/errors.rb" => format(rack, "@app.call(env)\n  rescue NoMethodError\n    [400, {}, []]"),
      "lib/quiet.rb" => format(rack, "return [400, {}, []] if env[\"QUERY_STRING\"].include?(\"[\")\n    @app.call(env)"),
      "app/middleware/quiet.rb" => format(rack, "@app.call(env)\n  rescue StandardError\n    [400, {}, []]"),
      "config/application.rb" => "class Application < Rails::Application\n  config.action_dispatch.rescue_responses[\"NoMethodError\"] = :bad_request\nend",
      "config/environments/production.rb" => "Rails.application.configure { config.exceptions_app = Quiet }",
      "config/initializers/patch.rb" => "ActiveSupport.on_load(:action_controller) { rescue_from(NoMethodError) { head 400 } }",
      "config/routes.rb" => "Rails.application.routes.draw { get \"a\", to: \"a#b\", constraints: ->(one) { one.params[:q].is_a?(String) } }" }.each do |path, text|
        refute open?(files: { path => text }), path
      end
    { "bin/bundle" => "def quietly\n  yield\nrescue StandardError\n  nil\nend", "test/quiet_test.rb" => "def quietly\n  yield\nrescue\n  nil\nend",
      "app/models/order.rb" => "class Order\n  def quietly\n    yield\n  rescue\n    nil\n  end\nend", "lib/plain.rb" => format(rack, "@app.call(env)"),
      "config/initializers/filter.rb" => "Rails.application.config.filter_parameters += [:q]",
      "config/environments/production.rb" => "Rails.application.configure { config.exceptions_app = routes }",
      "app/jobs/application_job.rb" => "class ApplicationJob < ActiveJob::Base\n  rescue_from(Exception) { |error| raise error }\nend",
      "app/mailers/application_mailer.rb" => "class ApplicationMailer < ActionMailer::Base\n  ActionMailer::MailDeliveryJob.rescue_from(Exception) { |error| raise error }\nend" }.each do |path, text|
        assert open?(files: { path => text }), path
      end
    ["class NoteJob < ApplicationJob\n  ApplicationController.rescue_from(Exception) { |error| raise error }\nend", "class Job < ApplicationController\n  rescue_from(Exception) { |error| raise error }\nend"].each do |text|
      refute open?(files: { "app/jobs/note_job.rb" => text }), text
    end
  end

  def test_a_word_in_a_comment_closes_nothing
    assert open?("# params.expect(:q)\n#{ACTION}", above: "# rescue_from NoMethodError")
  end

  def test_a_call_outside_the_controllers_is_not_followed
    text = "class Hamper\n  def q = params[:q].strip\nend"
    call = C.of("app/models/hamper.rb", text).first
    refute Sigfactory::RequestGuards.new({ "app/models/hamper.rb" => text }).open?(call.path, call.line, call.column, "q")
  end

  def test_a_key_that_a_path_may_hold_is_kept
    routed = ->(text, keys) { Sigfactory::RequestGuards.routed({ "config/routes.rb" => text }, keys) }
    assert_equal Set["id", "order_id", "code"], routed.("get \"orders/:code\", to: \"orders#show\"", Set["id", "order_id", "code", "q"])
    assert_equal Set["shelf_number", "number"], routed.("resources :shelves, param: :number", Set["shelf_number", "number", "q"])
    assert_equal Set["controller", "action", "format"], routed.("", Set["controller", "action", "format", "q"])
    assert_nil routed.("resources :shelves, param: KEY", Set["q"])
  end

  # What the finding says: a String answers each name, an Array and the
  # parameters do not, with Active Support loaded.
  def test_an_array_and_the_parameters_answer_none_of_the_names
    Shop.require!(self)
    code = "require \"action_controller\"; require \"active_support/all\"; names = #{C::NAMES.to_a.inspect}; " \
           "p names.reject { \"\".respond_to?(_1) }, names.select { [].respond_to?(_1) || ActionController::Parameters.new.respond_to?(_1) }"
    out, status = Bundler.with_unbundled_env { Open3.capture2e({ "BUNDLE_GEMFILE" => File.join(Shop.dir, "Gemfile") }, "bundle", "exec", "ruby", "-e", code, chdir: Shop.dir) }
    assert status.success?, out
    assert_equal "[]\n[]\n", out
  end

  def test_check_names_the_calls_that_a_list_fails
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/shelves_controller.rb"), <<~RUBY)
        class ShelvesController < ActionController::Base
          include Sized

          def show
            render plain: [params[:page].to_i, params[:q]&.strip, params[:id].to_i, params[:code].upcase, params[:size].to_i].inspect
          end
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "app/controllers/concerns"))
      File.write(File.join(dir, "app/controllers/concerns/sized.rb"), "module Sized\n  def size? = params[:size].is_a?(String)\nend\n")
      File.write(File.join(dir, "app/models/hamper.rb"), "class Hamper\n  def page(params) = params[:page].to_i\nend\n")
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  get \"shelves/:code\", to: \"shelves#show\"\nend\n")
      status, out, err = Shop.sigfactory(dir, "check", "app/controllers/shelves_controller.rb", "app/models/hamper.rb")
      assert_equal 1, status, err
      assert_equal ["5:33 params[:page]", "5:51 params[:q]"], out.scan(/shelves_controller\.rb:(\d+:\d+).*?(params\[:\w+\]) is an Array/).map { _1.join(" ") }
      refute_match(/hamper/, out)

      File.write(File.join(dir, "config/initializers/values.rb"), "class Array\n  def to_i = first.to_i\nend\n")
      _, out, = Shop.sigfactory(dir, "check", "app/controllers/shelves_controller.rb")
      assert_equal %w[params[:q]], out.scan(/(params\[:\w+\]) is an Array/).flatten
    end
  end
end
