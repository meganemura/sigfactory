require "test_helper"
require "open3"
class PageLocal < Minitest::Test
  def test_full_template
    Dir.mktmpdir do |root|
      Shop.copy(root,database:true)
      Probe.write(root,"app/controllers/orders_controller.rb", <<~SRC)
        class OrdersController < ActionController::Base
          def show = render(template: "orders/receipt", locals: { session: "ok" })
          def edit = render(partial: "orders/card", locals: { session: "ok" })
          def index = render(template: "orders/list")
        end
      SRC
      %w[receipt _card list].each { |name| Probe.write(root,"app/views/orders/#{name}.html.erb","<%= session.upcase %>\n") }
      script = <<~'SRC'
        require "./config/environment"
        %w[show edit index].each do |action|
          env = Rack::MockRequest.env_for("/")
          begin
            status,_,body = OrdersController.action(action).call(env)
            abort unless status == 200
            puts body.each.to_a.join.strip
          rescue ActionView::Template::Error => e
            raise unless e.cause.is_a?(NoMethodError) && e.cause.name == :upcase
            puts "NoMethodError"
          end
        end
      SRC
      out,err,s=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert s.success?,err
      p out.lines.map(&:strip)
      assert_equal %w[OK OK NoMethodError],out.lines.map(&:strip)
      code,msg,err=Shop.sigfactory(root,"check","--no-baseline")
      assert_includes [0,1],code,err
      rows=msg.lines.grep(%r{app/views/orders/.*upcase})
      puts rows
      assert_equal ["list"],rows.filter_map { |r| r[%r{orders/(receipt|_card|list)\.html},1] }
    end
  end
end
