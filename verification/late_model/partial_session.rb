require "test_helper"
require "open3"
class PartialSession < Minitest::Test
  def test_render
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      if ENV["OFF"] == "1"
        File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.check_templates = false" }
      end
      Probe.write(root, "app/controllers/orders_controller.rb", <<~SRC)
        class OrdersController < ActionController::Base
          def show = nil
        end
      SRC
      key = {"literal" => ":session", "escaped" => ':"sess\x69on"', "composed" => '("sess" + "ion").to_sym'}.fetch(ENV.fetch("FORM","escaped"))
      option = ENV["SPLAT"] == "1" ? %Q{**Hash[("a" + "s").to_sym, #{key}]} : "as: #{key}"
      render = case ENV.fetch("VIA", "hash")
               when "row", "options"
                 variable = ENV.fetch("VIA")
                 %Q{#{variable} = { partial: "orders/row", object: "ok" }; #{variable}[("a" + "s").to_sym] = #{key}; render(#{variable}#{", {}" if ENV["SECOND"] == "1"})}
               when "hash" then %Q{render "orders/row", { #{key} => "ok" }}
               when "object" then %Q{render partial: "orders/row", object: "ok", #{option}}
               when "collection" then %Q{render partial: "orders/row", collection: ["ok"], #{option}}
               else raise ArgumentError
               end
      Probe.write(root, "app/views/orders/show.html.erb", "<%= #{render} %>\n")
      Probe.write(root, "app/views/orders/_row.html.erb", "<%= session.upcase %>\n")
      script = 'require "./config/environment"; puts OrdersController.render(template: "orders/show", layout: false).strip'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "OK", out.strip
      code, msg, err = Shop.sigfactory(root,"check","--no-baseline")
      puts msg,err.lines.first(3)
      assert_includes [0,1],code,err
      facts = Sigfactory::Facts.load(File.join(root,".sigfactory/facts.json"))
      assert_equal ENV["OFF"] != "1", facts.check_templates
      p facts.templates.find { _1.path.end_with?("_row.html.erb") }&.undeclared_locals if facts.check_templates
      assert_empty msg.lines.grep(/_row.html.erb/)
    end
  end
end
