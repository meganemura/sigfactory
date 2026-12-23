require "test_helper"
class TemplateBaseline < Minitest::Test
  def test_baseline
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/views/orders/show.html.erb"
      Probe.write(root,"app/controllers/orders_controller.rb","class OrdersController < ActionController::Base\n  def show = nil\nend\n")
      Probe.write(root,path,"<%= session.nmae %>\n")
      baseline = File.join(root,".sigfactory/baseline.json")
      refute File.exist?(baseline)
      run_cli = lambda do |*args|
        status, out, err = Shop.sigfactory(root,*args)
        p [args,status,out.lines.grep(/views|baseline/),err.lines.first(2)]
        [status, out]
      end
      assert_equal 0, run_cli.call("init").first
      assert JSON.parse(File.read(baseline)).to_s.include?("nmae")
      assert_equal 0, run_cli.call("check","--frozen").first
      File.open(File.join(root,path),"a") { _1.puts "<%= session.szie %>" }
      stale = run_cli.call("check","--frozen").first
      assert_equal 2, stale
      status, out = run_cli.call("check")
      assert_equal 1, status
      assert_match(/show.html.erb:2:.*szie/,out)
      refute_match(/show.html.erb:1:.*nmae/,out)
      assert_equal [status,out],run_cli.call("check","--frozen")
    end
  end
end
