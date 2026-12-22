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

  def test_reads_write_nothing
    [
      "params[:id] + 1", "params.fetch(:id)", "params.key?(:id)", "params.slice(:id).to_h", "params.dup[:id] = 1",
      "declared(params, include_missing: false)", "ActionController::Parameters.new(params).permit(:id)",
      "self.params[:id]", "params = {}\nparams[:id] = 1", "params[:order][:total] = 1"
    ].each { |body| assert_equal [], written(body), body }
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

  # Grape 2 keeps the params in a variable of the endpoint.
  def test_a_write_through_the_variable
    assert_equal({ "id" => 2 }, Sigfactory::EndpointParams.new("get do\n  @params[:id] = 1\n  @params[:q]\nend\n").writes(1))
  end
  def test_only_a_literal_block_of_a_route_is_a_route
    reading = Sigfactory::EndpointParams.new("get do\nend\nbefore do\nend\nget(&proc do\nend)\nother.get do\nend\nget { [1].each { } }\n")
    assert_equal [1, 9], (1..9).select { reading.route?(_1) }
  end
end
