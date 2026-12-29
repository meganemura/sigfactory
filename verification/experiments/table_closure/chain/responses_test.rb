# frozen_string_literal: true

require "minitest/autorun"
require_relative "responses"

class ResponsesTest < Minitest::Test
  def model(source, reference = {})
    scan = Chain::Responses.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class ShopController; #{source}; end").value)
    scan.build
    scan.model(scan.exits, reference).close
  end

  def test_last_expression_and_void
    table = model(<<~RUBY, {"m:::ShopController#hidden" => [:void, "void"]})
      def move = redirect_to(item)
      def done = head(:ok)
      def show = render(item)
      def hidden = redirect_to(item)
      def later
        redirect_to(item)
        false
      end
    RUBY
    assert_equal "::Integer", table.fetch("m:::ShopController#move").type
    assert_includes table.fetch("m:::ShopController#move").requires, :wrapper_identity
    assert_equal "true", table.fetch("m:::ShopController#done").type
    assert_equal "false", table.fetch("m:::ShopController#later").type
    refute table.key?("m:::ShopController#show")
    refute table.key?("m:::ShopController#hidden")
  end

  def test_indexed_override_and_conflicting_exits
    assert_equal "false", model("def head(x) = false; def done = head(:ok)").fetch("m:::ShopController#done").type
    refute model("def run(x) = x ? head(:ok) : redirect_to(item)").key?("m:::ShopController#run")
  end
end
