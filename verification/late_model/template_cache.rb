# Run BOOT=1 on main, then no flags and FRESH=1 on the candidate, each in
# a separate process with the same initially empty SHOP_ROOT. Set OFF=1
# in all three processes for the explicit opt-out control.
require "test_helper"

class TemplateCache < Minitest::Test
  def test_default
    root = ENV.fetch("SHOP_ROOT")
    old = ENV["BOOT"] == "1"
    off = ENV["OFF"] == "1"
    if old
      assert_empty Dir.children(root)
      Shop.copy(root, database: true)
      Probe.write(root, "app/controllers/orders_controller.rb", "class OrdersController < ActionController::Base\n  def show = nil\nend\n")
      Probe.write(root, "app/views/orders/show.html.erb", "<%= session.nmae %>\n")
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_templates = false" } if off
    end
    if ENV["FRESH"] == "1"
      status, out, err = Shop.sigfactory(root, "facts")
      assert_equal 0, status, out + err
    end
    status, out, err = Shop.sigfactory(root, "check", "--no-baseline")
    assert_includes [0, 1], status, err
    facts = JSON.parse(File.read(File.join(root, ".sigfactory/facts.json")))
    lines = out.lines.grep(%r{app/views/orders/show.html.erb:1:.*nmae})
    p [facts["sigfactory"], facts["check_templates"], facts["inputs"]["digest"], lines]
    expected = !old && !off
    assert_equal [expected, expected], [facts.fetch("check_templates"), lines.any?]
  end
end
