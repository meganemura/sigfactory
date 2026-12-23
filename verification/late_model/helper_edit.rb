require "test_helper"
require "open3"
class HelperEdit < Minitest::Test
  def test_shadow
    Dir.mktmpdir do |root|
      Shop.copy(root,database:true)
      path = ENV.fetch("HELPER","lib/render_bridge.rb")
      Probe.write(root,"app/controllers/orders_controller.rb", <<~SRC)
        require_relative "../../#{path}"
        class OrdersController < ActionController::Base
          helper RenderBridge
          def show = nil
        end
      SRC
      Probe.write(root,"app/views/orders/show.html.erb","<%= display_row %>\n")
      Probe.write(root,"app/views/orders/_row.html.erb","<%= session.upcase %>\n")
      script = 'require "./config/environment"; begin; puts OrdersController.render(template: "orders/show", layout: false).strip; rescue ActionView::Template::Error => e; raise unless e.cause.is_a?(NoMethodError) && e.cause.name == :upcase; puts "NoMethodError"; end'
      results = %w[another session another].map do |key|
        Probe.write(root,path, <<~SRC)
          module RenderBridge
            def display_row
              render "orders/row", #{key}: "ok"
            end
          end
        SRC
        out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
        assert ok.success?,err
        assert_equal(key=="session" ? "OK" : "NoMethodError",out.strip)
        checks = [false,true].map do |fresh|
          assert_equal 0,Shop.sigfactory(root,"facts").first if fresh
          code,msg,err=Shop.sigfactory(root,"check","--no-baseline")
          assert_includes [0,1],code,err
          facts=Sigfactory::Facts.load(File.join(root,".sigfactory/facts.json"))
          assert facts.check_templates
          locals=facts.templates.find { _1.path.end_with?("_row.html.erb") }.undeclared_locals
          [locals.include?("session"),msg.lines.grep(/_row\.html\.erb:.*upcase/).any?]
        end
        p [path,key,out.strip,checks]
        checks
      end
      assert_equal [[false,true],[true,false],[false,true]].map { |r| [r,r] },results
    end
  end
end
