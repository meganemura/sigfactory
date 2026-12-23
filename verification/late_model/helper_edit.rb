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
      results = %w[another session another].map.with_index do |key, index|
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
        # With a separate checkout, keep the original cache through the
        # first edit. Forcing facts before it would hide migration failures.
        upgrading = ENV.key?("SEED_CHECKOUT") && index.zero?
        seed_facts(root) if upgrading
        checks = (upgrading ? [false, false] : [false, true]).map do |fresh|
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

  # Supply the root of a trusted, bundled sigfactory checkout (e.g. 3671f729).
  def seed_facts(root)
    script = <<~'RUBY'
      require "test_helper"
      status, _, err = Shop.sigfactory(ARGV.shift, "check", "--no-baseline")
      abort err unless [0, 1].include?(status)
    RUBY
    checkout = File.realpath(ENV.fetch("SEED_CHECKOUT"))
    options = {"BUNDLE_WITHOUT" => ENV["BUNDLE_WITHOUT"], "SIGFACTORY_CHECKER" => ENV["SIGFACTORY_CHECKER"]}
    _, err, ok = Bundler.with_unbundled_env do
      Open3.capture3(options, "bundle", "exec", "ruby", "-Itest", "-e", script, root, chdir: checkout)
    end
    assert ok.success?, err
    assert File.file?(File.join(root, Sigfactory::Workspace::FACTS))
  end
end
