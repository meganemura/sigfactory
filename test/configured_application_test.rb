# frozen_string_literal: true

# Only the application's configure block gets this receiver. Calls
# outside that block keep their own receiver.
require "test_helper"

class ConfiguredApplicationTest < Minitest::Test
  def test_replacing_instance_eval_changes_the_block_receiver
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_scripts = true" }
      File.write(File.join(dir, "config/initializers/parcel.rb"), <<~SOURCE)
        shop = Rails.application
        def shop.instance_eval(*args, &block)
          Object.new.instance_eval(*args, &block)
        end
      SOURCE
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, err
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_empty facts.expansions.fetch("configured_application")
    end
  end

  def test_the_inherited_signature_keeps_the_application_object
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_scripts = true" }
      File.write(File.join(dir, "config/initializers/parcel.rb"), <<~SOURCE)
        shop = Rails.application
        def shop.shipments = []
      SOURCE
      FileUtils.mkdir_p(File.join(dir, "config/environments"))
      File.write(File.join(dir, "config/environments/orders.rb"), <<~SOURCE)
        Rails.application.configure do |shop|
          config.receipt_host
          shipments
          shop.shipments
          missing_receiver
        end
        shipments
      SOURCE
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      lines = out.lines.grep(/^config\/environments\/orders.rb:/)
      assert_equal [5, 7], lines.map { _1.split(":")[1].to_i }, [lines, err].inspect
      assert_includes lines.first, "ApplicationObject"
      assert_includes lines.last, "::Object`"
    end
  end

  def test_check_scripts_reads_the_block_on_the_application
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_scripts = true\nSigfactory.check_templates = false\n", mode: "a")
      path = "config/environments/parcel.rb"
      FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
      File.write(File.join(dir, path), <<~SOURCE)
        Rails.application.configure do |shop|
          config.receipt_host
          shop.config.receipt_host
          config.unknown_shop_option
          missing_receiver
        end
        config
      SOURCE
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      lines = out.lines.grep(/^config\/environments\/parcel.rb:/)
      assert_equal [4, 5, 7], lines.map { _1.split(":")[1].to_i }, [lines, err].inspect
      assert_includes lines[0], "Configuration"
      assert_includes lines[1], "Shop::Application"
      assert_includes lines[2], "Object"
      refute_match(/^config\/sigfactory.rb:/, out)
    end
  end

  def test_a_replacement_cannot_lend_the_application_its_receiver
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_scripts = true" }
      File.write(File.join(dir, "config/initializers/parcel.rb"), <<~SOURCE)
        shop = Rails.application
        def shop.configure(&block)
          Object.new.instance_eval(&block)
        end
      SOURCE
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, err
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_empty facts.expansions.fetch("configured_application")
      notes = Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped)
      assert notes.any? { |owner, note| owner == "Rails" && note.subject == "application.configure" && note.reason.include?("receiver") }
    end
  end
end
