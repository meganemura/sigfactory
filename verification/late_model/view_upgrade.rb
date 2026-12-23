# SEED_CHECKOUT must point to a trusted pre-#778 checkout (5267e3a5). MODE=off tests explicit opt-out.
require "test_helper"
require "open3"
require "json"

class ViewUpgrade < Minitest::Test
  def test_cached_default
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      enabled = {"default" => true, "off" => false}.fetch(ENV.fetch("MODE", "default"))
      unless enabled
        File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_templates = false" }
      end
      path = "app/views/orders/show.html.erb"
      Probe.write(root, path, "<%= session.upcase %>\n")
      Probe.write(root, "app/controllers/orders_controller.rb", "class OrdersController < ActionController::Base; def show = nil; end\n")
      file = File.join(root, Sigfactory::Workspace::FACTS)
      FileUtils.rm_f(file)
      script = <<~'SRC'
        require "test_helper"
        status, msg, err = Shop.sigfactory(ARGV.shift, "check", "--no-baseline")
        abort msg + err unless [0,1].include?(status)
      SRC
      env = {"BUNDLE_WITHOUT" => ENV["BUNDLE_WITHOUT"], "SIGFACTORY_CHECKER" => ENV["SIGFACTORY_CHECKER"]}
      _, err, ok = Bundler.with_unbundled_env do
        Open3.capture3(env, "bundle", "exec", "ruby", "-Itest", "-e", script, root, chdir: ENV.fetch("SEED_CHECKOUT"))
      end
      assert ok.success?, err
      old = JSON.parse(File.read(file))
      assert_equal false, old.fetch("check_templates")
      lock = File.join(root, "Gemfile.lock")
      original = File.stat(lock)
      before = File.binread(lock)
      case ENV.fetch("LOCK_EDIT", "none")
      when "mtime"
        File.utime(original.atime, original.mtime - 60, lock)
        refute_equal original.mtime, File.mtime(lock)
        assert_equal before, File.binread(lock)
      when "bytes"
        # Alter only the digest, keeping dependencies and timestamp fixed.
        File.open(lock, "ab") { _1.write("\n") }
        File.utime(original.atime, original.mtime, lock)
        assert_equal original.mtime, File.mtime(lock)
        refute_equal before, File.binread(lock)
      when "none"
      else raise ArgumentError, "unknown LOCK_EDIT"
      end
      rows = [false, true].map do |fresh|
        assert_equal 0, Shop.sigfactory(root, "facts").first if fresh
        code, msg, err = Shop.sigfactory(root, "check", "--no-baseline")
        assert_includes [0,1], code, msg + err
        facts = Sigfactory::Facts.load(file)
        row = [facts.check_templates, msg.lines.any? { _1.include?("#{path}:1:") && _1.include?("upcase") }]
        p [fresh,row]
        row
      end
      assert_equal [[enabled, enabled]] * 2, rows
    end
  end
end
