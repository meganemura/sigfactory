# frozen_string_literal: true

require "test_helper"

# Rails gives an integration test the route helpers in method_missing, so a
# method of the name that the app defines anywhere above the test answers
# first. The signature of the test must not say the helper's type then.
class RoutedTestsTest < Minitest::Test
  INTEGRATION = "ActionDispatch::IntegrationTest"
  CALL = "test(\"a\") { order_path(3).pending? }"

  # What the test files hold, with whether `order_path(3).pending?` is
  # refused, as it is of the String that the helper gives.
  CASES = {
    "class ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => true,
    "class ActiveSupport::TestCase\n  def order_path(id) = Order.find(id)\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "class ActiveSupport::TestCase\n  def self.order_path(id) = 1\n  def order_paths = 1\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => true,
    "class #{INTEGRATION}\n  def order_path(id) = Order.find(id)\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "ActiveSupport::TestCase.define_method(:order_path) { |id| Order.find(id) }\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "ActiveSupport::TestCase.class_eval do\n  def order_path(id) = Order.find(id)\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "%w[order].each { |name| ActiveSupport::TestCase.define_method(\"\#{name}_path\") { |id| Order.find(id) } }\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "def order_path(id) = Order.find(id)\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "module Paths\n  def order_path(id) = Order.find(id)\nend\nclass ActiveSupport::TestCase\n  include Paths\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => false,
    "module Paths\n  def order_path(id) = Order.find(id)\nend\nclass ATest < #{INTEGRATION}\n  include Paths\n  #{CALL}\nend\n" => false,
    "module Paths\n  def order_path(id) = Order.find(id)\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => true,
    "class ATest < #{INTEGRATION}\n  def method_missing(name, *given) = Order.find(*given)\n  #{CALL}\nend\n" => false,
    "class BaseTest < #{INTEGRATION}\nend\nclass ATest < BaseTest\n  def method_missing(name, *given) = Order.find(*given)\n  #{CALL}\nend\n" => false,
    "class BaseTest < #{INTEGRATION}\nend\nclass ATest < BaseTest\n  define_method(:order_path) { |id| Order.find(id) }\n  #{CALL}\nend\n" => false,
    "class BaseTest < #{INTEGRATION}\n  def order_path(id) = Order.find(id)\nend\nclass ATest < BaseTest\n  #{CALL}\nend\n" => false,
    "class OtherTest < #{INTEGRATION}\n  def order_path(id) = Order.find(id)\nend\nclass ATest < #{INTEGRATION}\n  #{CALL}\nend\n" => true
  }.freeze

  def test_what_answers_ahead_of_a_route_helper_takes_its_type_away
    CASES.each do |text, refused|
      written = Sigfactory::Workspace.new(Shop::DIR).ahead_of_routes({ "test/a_test.rb" => text }, Shop.facts)
      files = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Sigfactory::Outline.of(text), Sigfactory::Contracts.shipped, written:)
      tests = files.values_at("a_test.rbs", "base_test.rbs").compact.join
      assert_includes tests, "include ::Sigfactory::RoutePathHelpers", text
      untyped = tests.include?("include ::Sigfactory::RouteUntypedHelpers") || tests.match?(/def order_path: .* -> untyped$/)
      assert_equal refused, !untyped, "#{text}\n#{tests}"
    end
  end

  def test_the_check_refuses_no_call_of_the_method_that_answers
    text, = CASES.find { |code, refused| !refused && code.start_with?("class ActiveSupport::TestCase") }
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/routed_test.rb"), "#{text.delete_suffix("end\n")}  test(\"b\") { main_app.nmae }\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/routed_test.rb")
      assert_equal ["nmae"], out.scan(/does not have method `(\w+\??)`/).flatten, out + err
      _, left, = Shop.sigfactory(dir, "untyped", "--all")
      assert_match(%r{test/routed_test\.rb:2 may answer order_path ahead of the route helper}, left)
    end
  end
end
