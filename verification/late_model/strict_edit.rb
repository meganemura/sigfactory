require "test_helper"
require "open3"

class StrictEdit < Minitest::Test
  def test_local_edit
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "app/controllers/orders_controller.rb", <<~SRC)
        class OrdersController < ActionController::Base
          def show = render(partial: "orders/left")
          def edit = render(partial: "orders/right")
        end
      SRC
      paths = %w[left right].map { "app/views/orders/_#{_1}.html.erb" }
      script = <<~'SRC'
        require "./config/environment"
        %w[show edit].each do |action|
          body = nil
          begin
            status, _, body = OrdersController.action(action).call(Rack::MockRequest.env_for("/"))
            abort unless status == 200 && body.each.to_a.join == "OK\n"
            puts "OK"
          rescue ActionView::Template::Error => e
            raise unless e.cause.is_a?(NoMethodError) && e.cause.name == :upcase
            puts e.cause.receiver.class.name
          ensure
            body.close if body.respond_to?(:close)
          end
        end
      SRC
      stamp = Time.at(1700000000)
      keys = %w[session another]
      rows = [:initial, :edit, :fresh].map do |phase|
        keys.reverse! if phase == :edit
        unless phase == :fresh
          paths.zip(keys).each do |path, key|
            full = File.join(root, path)
            text = "<%# locals: (#{key}: \"ok\") %>\n<%= session.upcase %>\n"
            assert_equal File.size(full), text.bytesize if phase == :edit
            Probe.write(root, path, text)
            File.utime(stamp, stamp, full)
            assert_equal stamp, File.mtime(full)
          end
        end
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        assert_equal keys.map { _1 == "session" ? "OK" : "ActionDispatch::Request::Session" }, out.lines.map(&:strip)
        assert_equal 0, Shop.sigfactory(root, "facts").first if phase == :fresh
        code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", *paths)
        assert_includes [0, 1], code, msg + err
        facts = Sigfactory::Facts.load(File.join(root, ".sigfactory/facts.json"))
        assert facts.check_templates
        result = paths.map do |path|
          row = facts.templates.find { _1.path == path }
          assert row, path
          assert_nil row.unread
          [row.locals, msg.lines.any? { _1.include?("#{path}:2:") && _1.include?("upcase") }]
        end
        p [phase, result]
        result
      end
      good = ['session: "ok"', false]
      bad = ['another: "ok"', true]
      assert_equal [[good, bad], [bad, good], [bad, good]], rows
    end
  end
end
