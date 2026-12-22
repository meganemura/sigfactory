# frozen_string_literal: true
# Run from the candidate with bundle exec ruby -Itest /path/to/replay.rb.
# The small local gem follows the ParcelBrowser fixture in test_libraries_test.
require "test_helper"
require "open3"
class VerifyLocation < Minitest::Test
  def test_location_inference_requires_the_configuration_to_run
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
      Probe.write(dir, "spec/spec_helper.rb", "require 'rspec/rails'\nrequire 'parcel_browser/rspec'\n")
      Probe.write(dir, "spec/rails_helper.rb", <<~SRC)
        require "spec_helper"
        RSpec.configure do |config|
          config.infer_spec_type_from_file_location!
        end
      SRC
      if ENV["INACTIVE_OPTIONS"] == "1"
        File.write(File.join(dir, ".rspec"), "<% if false %>\n--require rails_helper\n<% end %>\n")
      end
      expected = { enabled: true, inactive: false, override: false }
      expected.each do |name, available|
        path = "spec/features/#{name}_spec.rb"
        Probe.write(dir, path, <<~SPEC)
          require "#{name == :inactive ? "spec_helper" : "rails_helper"}"
          RSpec.describe "desk"#{name == :override ? ", type: :model" : ""} do
            it("opens") { desk("a") }
            it("refuses") { missing_control }
          end
        SPEC
        script = 'require_relative "config/environment"; exit RSpec::Core::Runner.run(ARGV)'
        out, err, status = Bundler.with_unbundled_env do
          Open3.capture3("bundle", "exec", RbConfig.ruby, "-I", lib, "-Ispec", "-rrspec/core", "-e", script, path, chdir: dir)
        end
        assert_equal 1, status.exitstatus, err
        assert_includes out, available ? "2 examples, 1 failure" : "2 examples, 2 failures"
        assert_match(/undefined .*missing_control/, out)
        assert_equal !available, out.match?(/undefined .*desk/), out
      end
      code, report, log = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal 1, code, log
      names = ->(line, method) do
        report.lines.filter_map { |row| row[%r{spec/features/(\w+)_spec.rb:#{line}:.*`#{method}`}, 1] }.sort
      end
      assert_equal %w[enabled inactive override], names.call(4, "missing_control"), report
      assert_equal %w[inactive override], names.call(3, "desk"), report
    end
  end
end
