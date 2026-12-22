# frozen_string_literal: true
# Run from the candidate with bundle exec ruby -Itest /path/to/replay.rb.
# The small local gem follows the ParcelBrowser fixture in test_libraries_test.
require "test_helper"
require "open3"
class VerifySpec < Minitest::Test
  def test_a_sibling_spec_cannot_supply_a_missing_method
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_tests = true" }
      lib = File.join(dir, "gems/parcel_browser/lib")
      FileUtils.mkdir_p(File.join(lib, "parcel_browser"))
      File.write(File.join(dir, "gems/parcel_browser/parcel_browser.gemspec"), <<~RUBY)
        Gem::Specification.new { |s| s.name = "parcel_browser"; s.version = "1.0.0"; s.summary = "x"; s.authors = ["x"]; s.files = []; s.instance_variable_set(:@full_gem_path, __dir__) }
      RUBY
      File.write(File.join(lib, "parcel_browser.rb"), "module ParcelBrowser\n  module Desk\n    def desk(name) = name\n  end\nend\n")
      File.write(File.join(lib, "parcel_browser/rspec.rb"), <<~RUBY)
        require "rspec/rails"
        require "parcel_browser"
        RSpec.configure do |config|
          config.include ParcelBrowser::Desk, type: :feature
        end
      RUBY
      File.open(File.join(dir, "config/initializers/parcel_browser.rb"), "w") do |file|
        file.puts "spec = Gem::Specification.load(Rails.root.join(\"gems/parcel_browser/parcel_browser.gemspec\").to_s)"
        file.puts "spec.activate unless Gem.loaded_specs.key?(\"parcel_browser\")"
      end
      FileUtils.mkdir_p(File.join(dir, "spec"))
      Probe.write(dir, "spec/rails_helper.rb", "require 'rspec/rails'\n")
      Probe.write(dir, "spec/a_spec.rb", "require 'rails_helper'\nrequire 'parcel_browser/rspec'\n")
      Probe.write(dir, "spec/b_spec.rb", <<~SPEC)
        require "rails_helper"
        RSpec.describe "other", type: :feature do
          it("opens") { desk("a") }
          it("refuses") { missing_control }
        end
      SPEC
      [false, true].each do |both|
        script = 'require_relative "config/environment"; require "rspec/rails"; exit RSpec::Core::Runner.run(ARGV)'
        files = both ? %w[spec/a_spec.rb spec/b_spec.rb] : ["spec/b_spec.rb"]
        out, err, status = Bundler.with_unbundled_env do
          Open3.capture3("bundle", "exec", RbConfig.ruby, "-I", lib, "-Ispec", "-e", script, *files, chdir: dir)
        end
        assert_equal 1, status.exitstatus, err
        assert_includes out, both ? "2 examples, 1 failure" : "2 examples, 2 failures"
        assert_match(/undefined .*missing_control/, out)
        assert_equal !both, out.match?(/undefined .*desk/), out
      end
      code, report, log = Shop.sigfactory(dir, "check", "--no-baseline", "spec/b_spec.rb")
      assert_equal 1, code, log
      assert_match(%r{spec/b_spec.rb:4:.*missing_control}, report)
      assert_match(%r{spec/b_spec.rb:3:.*desk}, report)
    end
  end
end
