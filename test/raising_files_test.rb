# frozen_string_literal: true

require "test_helper"

# An app may name `lib` as an autoload path and keep files there that no
# process loads, since Rails loads a file of such a path when its constant is
# asked for.
class RaisingFilesTest < Minitest::Test
  FILES = {
    # A script of a deploy tool, run by that tool alone.
    "lib/deploy/sync.rb" => "namespace :sync do\n  task(:down) { }\nend\n",
    # A constant that the name of the file does not say.
    "lib/pay_pal_link.rb" => "class PaypalLink\n  def address(order) = \"/orders/\#{order}\"\nend\n",
    "lib/ledger_lines.rb" => "class LedgerLines\n  def total = 5\nend\n"
  }.freeze

  def test_a_file_that_raises_is_read_as_text
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each { |path, text| Probe.write(dir, path, text) }
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub("    config.receipt_host =") { "    config.autoload_paths << \"\#{root}/lib\"\n#{_1}" })
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      assert_includes out + err, "lib/deploy/sync.rb raises when it is loaded, so it is read as text: NoMethodError"
      assert_includes out + err, "lib/pay_pal_link.rb raises when it is loaded, so it is read as text: Zeitwerk::NameError"
      facts = JSON.parse(File.read(File.join(dir, ".sigfactory/facts.json")))
      assert_equal %w[lib/deploy/sync.rb lib/pay_pal_link.rb], facts.fetch("unloaded").grep(%r{\Alib/})
      assert_includes facts.fetch("namespaces").map { _1.fetch("name") }, "LedgerLines"
      assert_includes facts.fetch("namespaces").map { _1.fetch("name") }, "Order"
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
    end
  end
end
