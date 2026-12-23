require "test_helper"
require "open3"
class RootHelper < Minitest::Test
  def test_shadow
    Dir.mktmpdir do |root|
      Shop.copy(root,database:true)
      path = ENV.fetch("HELPER","render_bridge.rb")
      Probe.write(root,path, <<~SRC)
        module RenderBridge
          def display_row
            render "orders/row", session: "ok"
          end
        end
      SRC
      Probe.write(root,"app/controllers/orders_controller.rb", <<~SRC)
        require_relative "../../#{path}"
        class OrdersController < ActionController::Base
          helper RenderBridge
          def show = nil
        end
      SRC
      Probe.write(root,"app/views/orders/show.html.erb","<%= display_row %>\n")
      Probe.write(root,"app/views/orders/_row.html.erb","<%= session.upcase %>\n")
      script='require "./config/environment"; puts OrdersController.render(template: "orders/show", layout: false).strip'
      out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?,err
      assert_equal "OK",out.strip
      code,msg,err=Shop.sigfactory(root,"check","--no-baseline")
      assert_includes [0,1],code,err
      facts=Sigfactory::Facts.load(File.join(root,".sigfactory/facts.json"))
      assert facts.check_templates
      p [path,out.strip,facts.templates.find { _1.path.end_with?("_row.html.erb") }&.undeclared_locals]
      assert_empty msg.lines.grep(/_row.html.erb/)
    end
  end
end
