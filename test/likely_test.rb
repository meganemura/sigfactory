# frozen_string_literal: true

require_relative "test_helper"

# Which findings of a check are of a kind that no graded app had a wrong one
# of, and how the check prints them.
class LikelyTest < Minitest::Test
  Likely = Sigfactory::Likely
  ROUTES = "config/routes.rb"

  def finding(message, path: ROUTES, line: 4, id: "Ruby::NoMethod")
    Sigfactory::Diagnostic.new(path:, line:, column: 0, severity: "error", id:, message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
  end

  def facts(answer, read_from: "app")
    route = Sigfactory::Facts::Route.new(lines: 5, path: ROUTES, line: 4, controller: "::OrdersController", action: "show", reason: nil, answer:)
    Shop.facts.with(routes: [route], read_from:)
  end

  def test_a_route_counts_where_rails_runs_nothing_for_its_action
    row = finding("Type `::OrdersController` does not have method `show`")
    assert_equal Likely::ACTION, Likely.kind(row, facts("none"))
    [nil, "method", "template"].each { assert_nil Likely.kind(row, facts(_1)), _1.inspect }
    assert_nil Likely.kind(row, facts("none", read_from: "text"))
    ["Type `::OrdersController` does not have method `edit`", "Type `(::OrdersController | nil)` does not have method `show`"].each { assert_nil Likely.kind(finding(_1), facts("none")), _1 }
    assert_nil Likely.kind(row.with(path: "app/models/order.rb"), facts("none"))
    assert_nil Likely.kind(row.with(line: 3), facts("none"))
  end

  def test_a_deprecated_method_counts_and_a_constant_or_a_test_does_not
    row = finding("The method is deprecated: Use URI::RFC2396_PARSER.escape instead", path: "app/models/order.rb", id: "Ruby::DeprecatedReference")
    assert_equal Likely::DEPRECATED, Likely.kind(row, facts(nil))
    assert_nil Likely.kind(row.with(message: "The constant is deprecated: Use Time instead"), facts(nil))
    assert_nil Likely.kind(row.with(path: "test/models/order_test.rb"), facts(nil))
  end

  def test_the_lines_name_each_kind_with_its_count
    route, call, other = finding("a"), finding("b"), finding("c")
    kind = { route => Likely::ACTION, call => Likely::DEPRECATED }.method(:[]).to_proc
    assert_equal <<~TEXT.lines(chomp: true), Likely.lines([other, call, route], kind, &:message)
      Likely (1): a route to an action that its controller does not have. 329 graded in 6 real apps, none wrong.
      a

      Likely (1): a call of a deprecated method. 4 graded in 3 real apps, none wrong (a small number).
      b

      Needs review (1): findings of these kinds can be wrong.
      c
    TEXT
    assert_equal 2, Likely.lines([route], kind, &:message).size
    assert_empty Likely.lines([], kind, &:message)
  end

  # Rails renders a template of the action's name where the controller has no
  # method for it, so such a route is right.
  def test_the_booted_app_says_what_answers_each_route
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      write = ->(path, text) { FileUtils.mkdir_p(File.dirname(File.join(dir, path))); File.write(File.join(dir, path), text) }
      write.(ROUTES, <<~RUBY)
        Rails.application.routes.draw do
          resources :orders, only: %i[index show edit]
          get "late", to: "late#show"
          get "apart", to: "apart#show"
          get "renamed", to: "renamed#show"
          get "stops", to: "stops#show"
          get "above", to: "above#show"
          get "outside", to: "outside#show"
        end
      RUBY
      write.("app/controllers/orders_controller.rb", "class OrdersController < ActionController::Base\n  def index = head(:ok)\nend\n")
      write.("app/controllers/late_controller.rb", "class LateController < ActionController::Base\n  private def action_missing(name) = head(:ok)\nend\n")
      # The inputs do not watch the folder of the first, the second gives its
      # action another name, and the third raises no StandardError when asked.
      # The last has a library's initialize ahead of the app's.
      # One folder lies outside the app and is no gem's, so nothing watches it.
      write.("app/controllers/apart_controller.rb", "class ApartController < ActionController::Base\n  prepend_view_path Rails.root.join(\"themes\")\nend\n")
      write.("app/controllers/renamed_controller.rb", "class RenamedController < ActionController::Base\n  def process(name, ...) = super(\"index\", ...)\n  def index = head(:ok)\nend\n")
      write.("app/controllers/outside_controller.rb", "class OutsideController < ActionController::Base\n  prepend_view_path Rails.root.join(\"../shared\")\nend\n")
      write.("app/controllers/above_controller.rb", "class AboveController < StartedController\n  include ActionController::Helpers\n  include ActionView::Layouts\nend\n")
      write.("app/controllers/started_controller.rb", "class StartedController < ActionController::API\n  def initialize = super\nend\n")
      write.("app/controllers/stops_controller.rb", "class StopsController < ActionController::Base\n  private def action_method?(name) = raise(NotImplementedError)\nend\n")
      write.("app/views/orders/show.html.erb", "<p>order</p>\n")
      status, out, err = Shop.sigfactory(dir, "check")
      assert_equal 1, status, err
      assert_equal <<~TEXT, out.lines.first(10).join, err
        Likely (1): a route to an action that its controller does not have. 329 graded in 6 real apps, none wrong.
        config/routes.rb:2:0: [error] Type `::OrdersController` does not have method `edit`

        Needs review (8): findings of these kinds can be wrong.
        config/routes.rb:3:0: [error] Type `::LateController` does not have method `show`
        config/routes.rb:4:0: [error] Type `::ApartController` does not have method `show`
        config/routes.rb:5:0: [error] Type `::RenamedController` does not have method `show`
        config/routes.rb:6:0: [error] Type `::StopsController` does not have method `show`
        config/routes.rb:7:0: [error] Type `::AboveController` does not have method `show`
        config/routes.rb:8:0: [error] Type `::OutsideController` does not have method `show`
      TEXT
      _, json, = Shop.sigfactory(dir, "check", "--json")
      assert_equal ["missing_action", *[nil] * 8], json.lines.map { JSON.parse(_1).fetch("likely") }

      # The inputs do not see a template that comes or goes behind a link.
      FileUtils.mkdir_p(File.join(dir, "shared/orders"))
      FileUtils.mv(File.join(dir, "app/views/orders/show.html.erb"), File.join(dir, "shared/orders/show.html.erb"))
      FileUtils.rmdir(File.join(dir, "app/views/orders"))
      File.symlink("../../shared/orders", File.join(dir, "app/views/orders"))
      2.times do
        _, json, = Shop.sigfactory(dir, "check", "--json")
        orders = json.lines.map { JSON.parse(_1) }.select { _1.fetch("message").include?("::OrdersController") }
        assert_equal [["edit", nil], ["show", nil]], orders.map { |row| [row.fetch("message")[/`(\w+)`$/, 1], row.fetch("likely")] }.sort_by(&:first)
        FileUtils.rm_f(File.join(dir, "shared/orders/show.html.erb"))
      end
    end
  end
end
