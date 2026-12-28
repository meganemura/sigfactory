# frozen_string_literal: true

require "test_helper"
require "sigfactory/endpoint_params"

# Which keys a text writes on the params of a Grape endpoint
# (EndpointParams). A use that is not on the list of reads is a write of
# any key, so these cases hold the reads that count and the ways to the
# object that must not pass for one.
class EndpointParamsTest < Minitest::Test
  # The keys written in a route's block with the body given.
  def written(body)
    Sigfactory::EndpointParams.new("get \":id\" do\n#{body}\nend\n").writes(1).keys
  end

  def test_declared_must_read_params_and_give_its_copy_straight_to_a_lookup
    reads = ->(body) { Sigfactory::EndpointParams.new("get do\n#{body}\nend").declared_reads?(1) }
    assert reads.("declared(params)[:id]; declared(params)['note']")
    [
      "params[:id]", "declared(other)[:id]", "declared(order.params)[:id]", "declared(params, include_missing: false)[:id]",
      "copy = declared(params); copy[:id] = 'bad'; copy[:id]", "declared(params)[:id]; declared({})[:id]",
      "declared(params)[:id] = 'bad'", "declared(params)[:id]; declared(params).clear"
    ].each { |body| refute reads.(body), body }
  end

  def test_reads_write_nothing
    [
      "params[:id] + 1", "params.fetch(:id)", "params.key?(:id)", "params.slice(:id).to_h", "params.dup[:id] = 1",
      "declared(params, include_missing: false)", "ActionController::Parameters.new(params).permit(:id)",
      "self.params[:id]", "params = {}\nparams[:id] = 1", "params[:order][:total] = 1"
    ].each { |body| assert_equal [], written(body), body }
  end

  # A text that spells no word of the params is read all the same where a
  # literal may hide one.
  def test_a_name_that_its_literal_hides
    ['endpoint.instance_eval("par\x61ms.clear")', 'endpoint.instance_eval("par" "ams.clear")'].each do |code|
      refute_empty Sigfactory::EndpointParams.new("def change(endpoint) = #{code}").writes_on_others(bare: false), code
    end
  end

  def test_a_write_that_names_its_key_counts_for_that_key
    assert_equal %w[id], written("params[:id] = \"5\"")
    assert_equal %w[id], written("self.params[\"id\"] ||= 5")
    assert_equal %w[id], written("params.delete(:id)")
    assert_equal %w[page], written("params[:page], rest = 1, 2")
    assert_equal %w[page], written("params[:page] += 1")
  end

  # Verify's three ways to the same object, and the ones beside them.
  def test_any_other_use_may_write_any_key
    [
      "params[key] = 1", "params.itself[:id] = \"5\"", "params.tap { |all| all[:id] = \"5\" }", "params.nested_under_indifferent_access",
      "other = params", "Importer.call(params)", "params.each { }", "params.merge!(id: \"5\")", "params.default = 1", "params.compare_by_identity",
      "[params]", "[\"\#{params}\"]", "params", "@params = {}", "@request ||= other"
    ].each { |body| assert_equal ["*"], written(body), body }
  end

  def test_a_line_that_opens_no_code_may_write_any_key
    reading = Sigfactory::EndpointParams.new("get \":id\" do\n  params[:id]\nend\n")
    assert_equal({ "*" => 2 }, reading.writes(2))
    assert_equal({ "*" => 1 }, Sigfactory::EndpointParams.new("get do").writes(1))
    assert_equal({ "*" => 1 }, Sigfactory::EndpointParams.new("").writes(1))
  end

  def test_a_def_is_read_from_the_line_it_opens_on
    reading = Sigfactory::EndpointParams.new("def shopper\n  params[:shopper] = 1\nend\n\ndef order = params[:id]\n")
    assert_equal({ "shopper" => 2 }, reading.writes(1))
    assert_equal({}, reading.writes(5))
  end

  # A service or a subscriber that holds the endpoint writes the same object.
  def test_writes_on_the_params_of_another_object
    reading = Sigfactory::EndpointParams.new("endpoint.params[:id] = \"5\"\nenv[\"api.endpoint\"].params.each { }\nparams[:own] = 1\nself.params[:own] = 1\nrequest.params[:q]\n")
    assert_equal({ "id" => 1, "*" => 2 }, reading.writes_on_others(bare: false))
  end

  # A service reaches the endpoint's params with no `x.params` in its text.
  def test_a_name_handed_to_a_call_may_write_any_key
    ["delegate :params, to: :@api", "send(:params)[:id] = 1", "method(\"params\").call", "x.instance_variable_get(:@params)", "each(&:params)", "call(*%i[id params])", "NAME = :params"].each do |text|
      assert_equal({ "*" => 1 }, Sigfactory::EndpointParams.new(text).writes_on_others(bare: false), text)
    end
    ["get(\"/\", params: { id: 1 })", "body[:params]", "attr_reader :params", "serialize :params, coder: JSON", "params do\nend"].each do |text|
      assert_empty Sigfactory::EndpointParams.new(text).writes_on_others(bare: false), text
    end
  end

  def test_a_params_with_no_receiver_outside_an_api
    text = "module Fix\n  def id = params[:id] = 1\n  def read = params[:q]\nend\n"
    assert_equal({ "id" => 2 }, Sigfactory::EndpointParams.new(text).writes_on_others(bare: true))
    assert_empty Sigfactory::EndpointParams.new(text).writes_on_others(bare: false)
    own = "class Search\n  attr_reader :params\n  def id = params[:id] = 1\nend\n"
    assert_empty Sigfactory::EndpointParams.new(own).writes_on_others(bare: true)
    evaluated = "api.instance_eval { params[:id] = 1 }\nparams[:q] = 1\n"
    assert_equal({ "id" => 1 }, Sigfactory::EndpointParams.new(evaluated).writes_on_others(bare: false))
  end

  # Code that runs on the endpoint may write its params without naming
  # them, or give the endpoint another params.
  def test_code_on_the_endpoint_that_names_no_params
    [
      "eval(\"other\")", "instance_eval(CODE)", "send(\"par\" + \"ams\")[:id] = 1", "send(\"params\".to_sym)[:id] = 1", "method(name).call", "instance_variable_get(name)",
      "def self.params = {}", "def params = {}", "class << self\n  def other = 1\nend", "extend(Other)", "self.singleton_class", "Late.new(binding)"
    ].each { |body| assert_equal ["*"], written(body), body }
    ["record.public_send(name)", "send(:order)", "instance_variable_get(:@order)", "instance_eval { order }", "order.extend(Other)", "def order = 1"].each { |body| assert_equal [], written(body), body }
  end

  def test_other_code_that_names_no_params
    others = lambda do |text, **given|
      Sigfactory::EndpointParams.new(text).writes_on_others(bare: false, **given).keys
    end
    [
      "api.instance_eval(\"params[:id] = 1\")", "eval(code)", "api.send(name)[:id] = 1", "api.send(name).store(:id, 1)", "api.instance_variable_get(name)",
      "def api.params = {}", "class << api\n  def params = {}\nend", "api.extend(Other)", "api.send(\"params\".to_sym)"
    ].each { |text| assert_equal ["*"], others.(text), text }
    [
      "record.public_send(name)", "Order.class_eval(\"def total = 1\")", "instance_variable_get(name)", "class << self\n  def params = {}\nend", "Order.extend(Other)", "record.send(name).to_s", "record.public_send(name).create!(total: 1)",
      "t.string :params, default: \"{}\""
    ].each { |text| assert_empty others.(text), text }
    assert_empty others.("api.extend(Other)", readers: ->(name) { name != "Other" })
  end

  def test_a_stub_in_a_test_names_the_params_of_what_it_stubs
    text = "let(:params) { {} }\nallow(controller).to receive(:params)\n"
    assert_empty Sigfactory::EndpointParams.new(text).writes_on_others(bare: false, test: true)
    assert_equal({ "*" => 1 }, Sigfactory::EndpointParams.new(text).writes_on_others(bare: false))
    any = "allow_any_instance_of(Grape::Endpoint).to receive(:params)"
    assert_equal({ "*" => 1 }, Sigfactory::EndpointParams.new(any).writes_on_others(bare: false, test: true))
  end

  def test_the_modules_that_define_params
    reading = Sigfactory::EndpointParams.new("module Reads\n  def params = {}\nend\nmodule Shop::Other\n  def order = params\nend\n")
    assert_equal %w[Reads], reading.readers
    assert_equal %w[Reads Other], reading.modules
  end

  # Grape 2 keeps the params in a variable of the endpoint.
  def test_a_write_through_the_variable
    assert_equal({ "id" => 2 }, Sigfactory::EndpointParams.new("get do\n  @params[:id] = 1\n  @params[:q]\nend\n").writes(1))
  end
  def test_only_a_literal_block_of_a_route_is_a_route
    reading = Sigfactory::EndpointParams.new("get do\nend\nbefore do\nend\nget(&proc do\nend)\nother.get do\nend\nget { [1].each { } }\n")
    assert_equal [1, 9], (1..9).select { reading.route?(_1) }
  end
end
