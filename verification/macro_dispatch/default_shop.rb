# frozen_string_literal: true

require "test_helper"
require "open3"
require_relative "default_cases"

class MacroDefaultShop < Minitest::Test
  def test_generated_methods
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = File.join(root, "config/application.rb")
      File.write(path, File.read(path).sub(/^    config\.to_prepare do\n.*?^    end\n/m, ""))
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |f| f.puts "\nSigfactory.infer_types = true" }
      names = %w[Position Keyword Closure Explicit Control]
      names.zip(CASES).each do |name, (_, source)|
        Probe.write(root, "app/models/pic_#{name.downcase}.rb", source.sub("  mk(", "  def self.install = mk(").gsub("Pic", "Pic#{name}").gsub(/\bmk\b/, "mk_#{name.downcase}"))
      end
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      script = 'require "./config/environment"; Rails.application.eager_load!; p ARGV.map { |name| klass = Object.const_get("Pic#{name}"); klass.install; klass.new.size }'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, *names, chdir: root) }
      assert ok.success?, err
      assert_equal ["x", "x", "x", 1, 1].inspect, out.lines.last.strip
      status, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + err
      results = names.map do |name|
        file = File.join(root, "sig/sigfactory/pic_#{name.downcase}.rbs")
        File.readlines(file).grep(/def size:/).fetch(0) { raise File.read(file) }.strip.split.last
      end
      p names.zip(results)
      assert_equal ["untyped"] * 3, results.take(3)
      assert_equal "::Integer", results.last if ENV["CHECK_PRECISION"] == "1"
    end
  end
end
