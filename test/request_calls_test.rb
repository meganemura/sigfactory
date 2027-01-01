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

  def looked(text) = C.looked_at({ "app/controllers/a.rb" => text }, Set["q"])

  def test_a_text_that_may_look_at_the_value_first_keeps_the_key
    ["return unless params[:q].is_a?(String)", "q = params[:q]\nhead :bad_request if Array === q", "case params[:q]\nwhen String then 1\nend",
     "params.expect(:q)", "params.expect(:page, :q)", "params.expect(order: [:q])", "return unless params[:q].respond_to?(:strip)"].each do |text|
      assert_equal Set["q"], looked(text), text
    end
    ["params[:q].strip", "return unless params[:page].is_a?(String)", "q.is_a?(String)", "params.expect(:page); params[:q].strip"].each { |text| assert_empty looked(text), text }
  end

  def test_a_question_about_the_value_keeps_the_key
    ["params[:q].strip if params[:q].in?(%w[a b])", "params[:q].to_sym if LIST.include?(params[:q])", "params[:q].strip if params[:q] == \"a\"",
     "params[:q].to_i if params[:q].to_s.match?(/\\A\\d+\\z/)", "q = params[:q]\nreturn if odd?(q)", "case params[:q]\nwhen \"a\" then 1\nend",
     "params[:q].strip if LIST.include?(params[:q].presence)", "params.values_at(:q).each { |one| check(one) }", "params.slice(:q)", "params.delete(:q)"].each do |text|
      assert_equal Set["q"], looked(text), text
    end
    ["params[:q].strip if params[:q].present?", "params[:q].strip unless params[:q].blank?", "params[:q].to_i if params[:q]", "params[:q] && params[:q].strip",
     "params[:q].presence&.strip", "params[:q].strip if params.key?(:q)", "params[:q].strip if LIST.include?(params[:size])"].each do |text|
      assert_empty looked(text), text
    end
    assert_empty C.looked_at({ "bin/bundle" => "def quietly\n  yield\nrescue StandardError\n  nil\nend" }, Set["q"])
    assert_empty C.looked_at({ "app/views/orders/index.html.erb" => "form.text_field(:q, value: params[:q])" }, Set["q"])
  end

  def test_a_text_that_tests_every_value_takes_them_all
    ["def plain(key)\n  head 400 unless params[key].is_a?(String)\nend", "params.each { |_, one| head 400 if one.is_a?(Array) }",
     "params.values.any?(Array) and head(400)", "request.params.any? { |_, one| one.is_a?(Array) }", "def flat(params) = params.none? { |_, one| one.is_a?(Hash) }",
     "request.query_parameters.each_value { |one| raise unless one.is_a?(String) }"].each { |text| assert_nil looked(text), text }
    ["params.each { |_, one| one.is_a?(Order) }", "one.is_a?(String) && params[:size]", "params = line.split\nparams.reject { |one| one.is_a?(Array) }"].each { |text| assert_empty looked(text), text }

    plain = { "app/controllers/orders_controller.rb" => "Plain.check(params)" }
    assert_nil C.looked_at(plain.merge("lib/plain.rb" => "module Plain\n  def self.check(values) = values.each { |_, one| raise if one.is_a?(Array) }\nend"), Set["q"])
    assert_empty C.looked_at(plain.merge("lib/plain.rb" => "module Plain\n  def self.other(values) = values.is_a?(Array)\nend"), Set["q"])
    made = { "app/controllers/orders_controller.rb" => "Plain.new(params)" }
    assert_nil C.looked_at(made.merge("lib/plain.rb" => "class Plain\n  def initialize(values) = values.each { |_, one| raise if one.is_a?(Array) }\nend"), Set["q"])
  end

  def test_a_rescue_of_a_job_or_a_mailer_takes_nothing_from_an_action
    ["class ApplicationJob < ActiveJob::Base\n  rescue_from(Exception) { |error| raise error }\nend",
     "class ApplicationMailer < ActionMailer::Base\n  ActionMailer::MailDeliveryJob.rescue_from(Exception) { |error| raise error }\nend",
     "class NoteJob < ApplicationJob\n  def watch\n    yield\n  rescue\n    nil\n  end\nend"].each { |text| assert_empty looked(text), text }
    ["class NoteJob < ApplicationJob\n  ApplicationController.rescue_from(Exception) { |error| raise error }\nend",
     "class Job < ApplicationController\n  rescue_from(Exception) { |error| raise error }\nend",
     "class NoteJob < ApplicationJob\nend\nrescue_from(Exception) { |error| raise error }"].each { |text| assert_nil looked(text), text }
  end

  def test_a_rescue_around_every_action_takes_them_all
    ["rescue_from NoMethodError, with: :bad", "rescue_from StandardError", "rescue_from ::Exception do\nend", "rescue_from(*ERRORS)",
     "def guard\n  yield\nrescue\n  head 400\nend", "def guard\n  yield\nrescue ActiveRecord::RecordNotFound, StandardError\n  head 400\nend"].each { |text| assert_nil looked(text), text }
    ["rescue_from ActiveRecord::RecordNotFound, with: :missing", "def guard\n  yield\nrescue ActiveRecord::RecordNotFound\n  head 404\nend"].each { |text| assert_empty looked(text), text }
  end

  def test_a_key_that_a_path_may_hold_is_kept
    routes = { "config/routes.rb" => "get \"orders/:code\", to: \"orders#show\"" }
    assert_equal Set["id", "order_id", "code"], C.routed(routes, Set["id", "order_id", "code", "q"])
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
      assert_equal ["3:33 params[:page]", "3:51 params[:q]"], out.scan(/shelves_controller\.rb:(\d+:\d+).*?(params\[:\w+\]) is an Array/).map { _1.join(" ") }
      refute_match(/hamper/, out)

      File.write(File.join(dir, "config/initializers/values.rb"), "class Array\n  def to_i = first.to_i\nend\n")
      _, out, = Shop.sigfactory(dir, "check", "app/controllers/shelves_controller.rb")
      assert_equal %w[params[:q]], out.scan(/(params\[:\w+\]) is an Array/).flatten
    end
  end
end
