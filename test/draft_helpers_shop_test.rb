# frozen_string_literal: true

# The reporting tools run without the Shop bundle. Keep examples that
# boot Shop in the test matrix that installs it.
require "test_helper"
require "stringio"
load File.expand_path("../bin/check-hand", __dir__) unless defined?(CheckHand)

class DraftHelpersShopTest < Minitest::Test
  def test_a_test_helper_can_expose_a_draft_argument
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n")
        FileUtils.mkdir_p(%w[app/services sig/hand])
        File.write("app/services/parcel_meter.rb", "class ParcelMeter\n  def label(value) = value.to_s\nend\n")
        File.write("test/parcel_meter_test.rb", <<~RUBY)
          require "test_helper"
          class ParcelMeterTest < ActiveSupport::TestCase
            def meter = ParcelMeter.new
            test "labels" do
              meter.label("ok")
              meter.label(nil)
            end
            def reading = ParcelMeter.new
            attr_reader :reading
            test "replaced helper" do
              @reading = "paid"
              reading.upcase
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def label: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_meter_test\.rb/)
        end
        generated = File.binread("sig/sigfactory/parcel_meter_test.rbs")
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/parcel_meter_test\.rb:6:/, findings.first)
        # A config edit must override the saved check_tests switch.
        config = File.read("config/sigfactory.rb")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = false\n")
        assert_empty check.call("String")
        File.write("config/sigfactory.rb", config)
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'test'\nend\n")
        assert_equal findings, check.call("String")
        assert_empty check.call("String?")
        # Regenerate with the optional declaration in place so the
        # saved tree and the draft share the same generated files.
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert_equal generated, File.binread("sig/sigfactory/parcel_meter_test.rbs"), err
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def label: (String) -> String\nend\n")
        comparison = lambda do
          out = StringIO.new
          errors = StringIO.new
          status = CheckHand.run(dir, out, errors, saved: "before")
          refute_equal 2, status, out.string + errors.string
          assert_includes errors.string, "new diagnostics against saved signatures"
          out.string.lines.grep(/parcel_meter_test\.rb/)
        end
        assert_equal findings, comparison.call
        FileUtils.cp("sig/hand/parcel_meter.rbs", "before/hand/parcel_meter.rbs")
        assert_empty comparison.call
        assert_equal generated, File.binread("sig/sigfactory/parcel_meter_test.rbs")
        File.write("test/shared.rb", "# A second definition\nclass ParcelMeterTest; def meter = Object.new; end\n")
        assert_empty check.call("String")
      end
    end
  end
end
