require "test_helper"
require "open3"

# One action per partial. A shared template diagnostic cannot identify which
# of its callers supplied a nil value. This fixture makes attribution unique.
class StrictSites < Minitest::Test
  CASES = {
    "show"    => ["nil", '"ok"', "OK"],
    "edit"    => ["nil", nil, "NilClass"],
    "new"     => ["nil", "nil", "NilClass"],
    "index"   => ['"default"', '"ok"', "OK"],
    "update"  => ['"default"', nil, "DEFAULT"],
    "create"  => ['"default"', "nil", "NilClass"],
    "destroy" => [nil, nil, "ActionDispatch::Request::Session"]
  }.freeze

  def test_strict_sites = check_sites("session.upcase", "NilClass")
  def test_safe_navigation = check_sites("session&.upcase", "")

  def check_sites(expression, nil_result)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      methods = CASES.map do |action, (default, supplied, _)|
        params = default ? "session: #{default}" : ""
        locals = supplied ? ", locals: {session: #{supplied}}" : ""
        Probe.write(root, "app/views/orders/_probe_#{action}.html.erb",
                    "<%# locals: (#{params}) %>\n<%= #{expression} %>\n")
        "  def #{action} = render(partial: \"orders/probe_#{action}\"#{locals})"
      end
      Probe.write(root, "app/controllers/orders_controller.rb",
                  "class OrdersController < ActionController::Base\n#{methods.join("\n")}\nend\n")
      script = <<~'SRC'
        require "./config/environment"
        ARGV.each do |action|
          begin
            status, _, body = OrdersController.action(action).call(Rack::MockRequest.env_for("/"))
            abort unless status == 200
            puts body.each.to_a.join.strip
          rescue ActionView::Template::Error => e
            raise unless e.cause.is_a?(NoMethodError) && e.cause.name == :upcase
            puts e.cause.receiver.class.name
          end
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env do
        Open3.capture3(RbConfig.ruby, "-e", script, *CASES.keys, chdir: root)
      end
      assert ok.success?, err
      actual = out.lines.map(&:strip)
      assert_equal CASES.values.map { |row| row.last == "NilClass" ? nil_result : row.last }, actual
      failed = CASES.keys.zip(actual).filter_map { |name, value| name if value.end_with?("NilClass", "::Session") }
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline")
      assert_includes [0, 1], code, err
      facts = Sigfactory::Facts.load(File.join(root, ".sigfactory/facts.json"))
      assert facts.check_templates
      CASES.each do |name, (default, _, _)|
        row = facts.templates.find { _1.path.end_with?("/_probe_#{name}.html.erb") }
        assert row, name
        assert_nil row.unread
        assert_equal(default ? "session: #{default}" : "", row.locals)
      end
      warned = msg.scan(%r{orders/_probe_(\w+)\.html\.erb:2:.*upcase}).flatten.uniq
      puts msg.lines.grep(%r{views/orders/|orders_controller.rb:})
      p expression: expression, missed: failed - warned, false_findings: warned - failed
      assert_equal failed.sort, warned.sort
    end
  end
end
