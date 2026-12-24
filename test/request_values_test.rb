# frozen_string_literal: true

require_relative "test_helper"

class RequestValuesTest < Minitest::Test
  V = Sigfactory::RequestValues
  W = Sigfactory::RequestWrites

  # What the calls of a text hand on, as `name 0:key`.
  def handed(text)
    V.of(text).flat_map do |(line, name), row|
      (row.places.to_a + row.keywords.to_a).map { |at, value| "#{line} #{name} #{at}:#{value.key}" }
    end.sort
  end

  def test_a_read_of_the_parameters_that_a_call_hands_on_is_found
    assert_equal ["1 redeem 0:token"], handed("Token.redeem(params[:token])")
    assert_equal ["1 redeem 0:token"], handed("Token.redeem(params[\"token\"].presence)")
    assert_equal ["1 redeem 1:a", "1 redeem by:b"], handed("Token.redeem(1, params[:a], by: params[:b])")
    assert_equal ["2 redeem 0:token"], handed("Token.\n  redeem(params[:token])").map { _1.sub(/\A1/, "2") }
  end

  def test_no_other_value_is
    ["Token.redeem(token)", "Token.redeem(order[:token])", "Token.redeem(self.params[:token])", "Token.redeem(params(1)[:token])", "Token.redeem(params[key])",
     "Token.redeem(params[:token].to_s)", "Token.redeem(params[:token][0])", "Token.redeem(params[:token][:code])", "Token.redeem(params[:token].presence[:code])", "Token.redeem(params[:token][\"code\"])", "Token.redeem(params&.[](:token))", "Token.redeem(params[:token] || 1)",
     "Token.redeem(*params[:token])", "Token.redeem(*rest, params[:token])", "Token.redeem(params[:token, 1])", "Token.redeem(params[1])", "Token.redeem(by: params[:b], **more)",
     "Token.redeem(by: params[:b], key => 1)", "Token.redeem(by: params[:b], by: 1)", "Token.redeem(params[:token].presence { 1 })", "Token.redeem(params { 1 }[:token])"].each do |text|
      assert_empty handed(text), text
    end
  end

  # Two calls of one name on a line are one row for the checker.
  def test_calls_of_one_name_on_a_line_must_agree
    assert_empty handed("a.take(params[:x]); b.take(params[:y])").grep(/take/)
    assert_equal ["1 take 0:x"], handed("a.take(params[:x], 1); b.take(params[:x], params[:y])").grep(/take/)
  end

  def call(arguments, keywords = {})
    Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "redeem", kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments: arguments, keywords: keywords, spread: false)
  end

  def test_only_what_has_no_type_takes_one
    row = V.of("Token.redeem(params[:a], params[:b], by: params[:c])").fetch([1, "redeem"])
    typed = V.typed(call([%w[send untyped], %w[send ::String]], { "by" => "untyped" }), row) { true }
    assert_equal [["send", V::TYPE], %w[send ::String]], typed.arguments
    assert_equal({ "by" => V::TYPE }, typed.keywords)
    kept = V.typed(call([%w[send untyped], %w[send untyped]], { "by" => "untyped" }), row) { _1.key == "b" }
    assert_equal ["untyped", V::TYPE], kept.arguments.map(&:last)
    assert_equal({ "by" => "untyped" }, kept.keywords)
  end

  def test_a_type_that_came_from_a_request_is_known
    assert V.holds?(V::TYPE)
    assert V.holds?((V::TYPES.reverse + ["::Symbol"]).join(" | "))
    refute V.holds?("::String | nil")
    refute V.holds?(nil)
  end

  # A call that the checker refuses takes the type away from the parameter
  # that the same method hands to it, and from no other.
  def test_a_parameter_that_a_refused_call_takes
    text = "class Token\n  def self.make(code, note)\n    create!(code: code)\n    note.to_s\n  end\n\n  def other(code) = keep(code)\nend\n"
    row = ->(method, name, type = V::TYPE) { Sigfactory::Parameters::Decision.new(owner: "::Token", method:, parameter: name, type:, reason: nil) }
    rows = [row.("self.make", "code"), row.("self.make", "note", "#{V::TYPE} | ::Symbol"), row.("other", "code")]
    refused = ->(given) { V.refused([given.with(path: "a.rb", line: 3)], rows, { "a.rb" => text }) }
    assert_equal [["::Token", "self.make", "code"]], refused.(call([], { "code" => "(#{V::TYPE})" }).with(kind: "error"))
    assert_equal [["::Token", "self.make", "code"]], refused.(call([["lvar", V::TYPE]]).with(kind: "error"))
    assert_empty refused.(call([], { "code" => V::TYPE }))
    assert_empty refused.(call([%w[lvar ::String]]).with(kind: "error"))
    assert_empty V.refused([call([["lvar", V::TYPE]]).with(path: "a.rb", line: 3, kind: "error")], [row.("self.make", "code", "::String")], { "a.rb" => text })
  end

  def opened?(text) = !V.opened({ "a.rb" => text }).nil?

  def test_code_that_changes_the_query_or_the_body_closes_every_key
    ["request.query_parameters[:a] = 1", "request.query_parameters.merge!(a: 1)", "request.request_parameters = given", "request.GET.store(\"a\", 1)", "keep(request.POST)",
     "form = request.request_parameters", "ActionDispatch::Request.parameter_parsers = own", "ActionDispatch::Request.parameter_parsers[:xml] = own", "config.active_support.parse_json_times = true",
     "ActiveSupport.parse_json_times ||= true", "env[\"rack.request.form_hash\"] = given", "env[\"action_dispatch.request.request_parameters\"] = given", "def query_parameters = given", "def POST = given",
     "request.send(:request_parameters=, given)", "request.stubs(query_parameters: given)", "allow(request).to receive(:query_parameters)", "request.query_parameters.each { |key, value| value }",
     "class Own\n  def call(env)\n    keep(request.query_parameters)\n  end\nend", "class ParcelsController < ApplicationController\n  def process_action(*) = keep(request.query_parameters)\nend",
     "class ParcelsController < Own::Metal\n  def show = keep(request.query_parameters)\nend"].each do |text|
      assert opened?(text), text
    end
  end

  # Rails has joined them by the time an action runs, so what one does with
  # them reaches no key.
  def test_what_changes_no_value_of_the_parameters
    ["class ParcelsController < ApplicationController\n  def show = keep(request.query_parameters)\nend", "class ParcelsController < ApplicationController\n  def show = request.request_parameters.merge!(a: 1)\nend",
     "request.query_parameters[:entry]", "event.payload[:request].query_parameters.merge(event.payload[:request].request_parameters)", "request.query_parameters.key?(:a)", "request.query_parameters.to_query", "keep(query_parameters: 1)", "{ request_parameters: 1 }", "params[:query]", "total = 1"].each do |text|
      refute opened?(text), text
    end
  end

  # RequestWrites gives one place for all the keys it is asked about.
  def test_only_the_keys_that_a_text_writes_are_closed
    asked = 0
    places = ->(written) { ->(keys) { (asked += 1) && keys.intersect?(written) ? keys.to_h { [_1, "a.rb:1"] } : {} } }
    keys = %w[a b c d e f g].to_set
    assert_equal({ "c" => "a.rb:1", "f" => "a.rb:1" }, W.closed(keys, &places.(Set["c", "f"])))
    assert_empty W.closed(keys, &places.(Set[]))
    asked = 0
    assert_equal keys, W.closed(keys, &places.(keys | [W::NONE])).keys.to_set
    assert_equal 2, asked
  end
  def test_a_method_of_a_request_named_for_a_send_opens_it
    ["request.public_send(:GET)[\"item\"] = 1", "%i[GET POST].each { |name| request.public_send(name)[\"item\"] = 1 }", "SOURCES = %w[GET POST]", "request.method(\"POST\").call",
     "class String\n  def presence = to_sym\nend", "String.define_method(:presence) { to_sym }", "class String\n  alias presence to_sym\nend"].each { |text| assert opened?(text), text }
    ["match \"a\", via: %i[GET POST]", "%w[GET HEAD].include?(request.method)", "request.request_method == \"GET\"", "request.method.in?(%w[GET POST])", "verbs = route.verb.split(\"|\") - %w[GET HEAD]", "def served(path, method: \"GET\") = path", "case request.method\nwhen \"GET\", \"POST\" then 1\nend",
     "Net::HTTP.start(host, method: \"POST\")", "validates :title, presence: true", "params[:title].presence"].each { |text| refute opened?(text), text }
  end

  # The callback of a first action may change the query, and the action that
  # shows the exception reads it again.
  def test_a_second_action_on_the_request_reads_what_the_first_wrote
    first = "class ParcelsController < ApplicationController\n  before_action { request.query_parameters[:item] = 1 }\nend"
    assert_nil V.opened("a.rb" => first)
    assert V.opened("a.rb" => first, "config/application.rb" => "config.exceptions_app = routes")
  end

  def test_a_route_that_gives_a_key_another_value_is_read_from_the_text
    keys = Set["item", "size"]
    routed = ->(line, path = "config/routes.rb") { V.routed({ path => "Rails.application.routes.draw do\n  #{line}\nend\n" }, keys).keys.sort }
    ["get \"big\", to: \"crates#show\", item: :big if Rails.env.production?", "scope(item: ENV[\"BIG\"] ? 1..2 : \"small\") { get \"big\", to: \"crates#show\" }", "get \"big\", to: \"crates#show\", defaults: { \"item\" => Date.current }",
     "with_options(item: :big) { get \"big\", to: \"crates#show\" }"].each { |line| assert_equal ["item"], routed.call(line), line }
    ["get \"big\", to: \"crates#show\", **more", "get \"big\", more", "scope more do\nend", "defaults(more) { }", "get \"big\", to: \"crates#show\", name => :big"].each { |line| assert_equal %w[item size], routed.call(line), line }
    ["get \"big\", to: \"crates#show\", item: \"big\", size: 1", "get \"big\", to: \"crates#show\", as: :big, via: :all", "get \"big/:item\", to: \"crates#show\", constraints: { item: /\d+/ }", "mount Desk::Engine => \"/desk\"", "mount Desk::Engine, at: \"/desk\"",
     "resources :crates, only: %i[show]", "devise_for :users", "get path, to: \"crates#show\"", "namespace name do\nend", "direct(:book) { |book, more| route_for :shelf, book, more }", "authenticate :user, lambda { |user| user.staff? }"].each { |line| assert_empty routed.call(line), line }
    assert_equal ["item"], V.routed({ "config/routes/desk.rb" => "get \"big\", item: :big" }, keys).keys
    assert_empty V.routed({ "app/models/crate.rb" => "keep item: :big" }, keys)
  end

  def test_what_a_file_of_a_library_writes_is_told_by_key
    assert_equal({ "*" => "parcel lib/parcel.rb:2" }, W.every("module Parcel\n  def param!(name, kind) = params[name] = kind.parse(params[name])\nend\n", "parcel lib/parcel.rb"))
    assert_equal({ "*" => "parcel lib/parcel.rb:2" }, W.every("module Parcel\n  def param!(name, kind) = Reader.new(params, name, kind).read\nend\n", "parcel lib/parcel.rb"))
    assert_equal({ "day" => "parcel lib/parcel.rb:2" }, W.every("module Parcel\n  def day! = params[:day] = Date.current\nend\n", "parcel lib/parcel.rb"))
    assert_empty W.every("module Parcel\n  def page = params[:page].to_i\nend\n", "parcel lib/parcel.rb")
  end

  # What Devise does: it hands the parameters to a class of its own.
  def test_a_class_of_a_library_may_keep_what_it_only_reads
    maker = "module Parcel\n  def sorter = @sorter ||= Parcel::Sorter.new(name, params)\nend\n"
    told = ->(inside) { W.every(maker, "parcel lib/parcel.rb") { |name| name == "Sorter" ? ["module Parcel\n  class Sorter\n#{inside}\n  end\nend\n"] : [] } }
    start = "    def initialize(name, params)\n      @name = name\n      @params = params\n      sort\n    end\n"
    reads = "    def sorted = @params.fetch(@name) { @params[@name].respond_to?(:permit) }\n    def told(parameters) = parameters.permit(:a)"
    assert_equal({ "*Sorter" => "parcel lib/parcel.rb" }, told.call(start + reads))
    ["    def sort = @params[@name] = :odd", "    def sort = @params[:day] = :odd", "    def sort = @params", "    def sort = Box.new(@params)", "    def sort = @params.each { |pair| pair }.sort!",
      "    def sort = (@other = @params)", "    attr_reader :params", "    def sort = instance_variable_get(name)[:day] = :odd", "    include Boxed", "    def sort = send(name)", "    def request = @name",
      "    def sort = @name.params[@name] = :odd", "    class << self\n      attr_reader :one\n    end"].each do |line|
      assert_equal ["*"], told.call("#{start}#{line}").keys, line
    end
    assert_equal ["*"], told.call("    def initialize(name, params)\n      params[name] = :odd\n    end").keys
    assert_equal ["*"], told.call("    def initialize(*given)\n      @given = given\n    end").keys
    assert_equal ["*"], W.every(maker, "parcel lib/parcel.rb") { ["class Sorter < Box\n#{start}end\n"] }.keys
    assert_equal ["*"], W.every(maker, "parcel lib/parcel.rb") { ["class Sorter\n#{start}end\n", "class Sorter\n  def more = 1\nend\n"] }.keys
  end

  def test_a_class_of_a_library_that_the_app_opens_writes_what_it_likes
    found = { "*Sorter" => "parcel lib/parcel.rb", "day" => "parcel lib/day.rb:1" }
    assert_equal({ "day" => "parcel lib/day.rb:1" }, W.beside(found, "app/models/box.rb" => "class Box\nend\n"))
    assert_equal({ "day" => "parcel lib/day.rb:1", "*" => "parcel lib/parcel.rb" }, W.beside(found, "app/models/box.rb" => "class Box < Parcel::Sorter\nend\n"))
  end

  # The reviewed list holds one body of this method, and this is another.
  def test_another_body_of_a_reviewed_method_counts
    text = "module Sentry\n  module Rails\n    module ControllerTransaction\n      def sentry_around_action = Report.new.keep(request.params)\n    end\n  end\nend\n"
    assert_equal ["*"], W.every(text, "sentry-rails lib/a.rb") { [] }.keys
  end

  # What page caching does: the controller stands in a variable, as in a test.
  def test_a_library_may_keep_the_controller
    assert_empty W.every("class Pages\n  def initialize(controller) = @controller = controller\n  def folder = @controller.send(@folder)\nend\n", "pages lib/pages.rb") { [] }
    assert_empty W.every("class Pages\n  def told = Reporter.notice(request.env)\n  def again(name) = name.constantize.action(:new).call(request.env)\nend\n", "pages lib/pages.rb") { [] }
  end
end
