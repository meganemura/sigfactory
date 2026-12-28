# frozen_string_literal: true

# The reporting tools run without the Shop bundle. Keep examples that
# boot Shop in the test matrix that installs it.
require "test_helper"
require "stringio"
load File.expand_path("../bin/check-hand", __dir__) unless defined?(CheckHand)

class DraftHelpersShopTest < Minitest::Test
  def test_a_memoized_factory_can_expose_a_draft_argument
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n")
        FileUtils.mkdir_p(%w[spec test/factories sig/hand])
        File.write("app/models/customer.rb", "\nclass Customer\n  def badge(value) = value.to_s\nend\n", mode: "a")
        File.write("test/factories/customers.rb", <<~RUBY)
          FactoryBot.define do
            factory :customer do
              name { "Aki" }
              email { "aki@example.com" }
            end
          end
        RUBY
        File.write("config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
        File.write("spec/rails_helper.rb", <<~RUBY)
          require "rspec/rails"
          RSpec.configure { |config| config.include FactoryBot::Syntax::Methods }
        RUBY
        File.write("spec/customer_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe Customer do
            let(:buyer) { create(:customer) }
            it "formats a badge" do
              buyer.badge("paid")
              buyer.badge(nil)
            end
            let(:replacement) { create(:customer) }
            let(:replacement) { "paid" }
            it "uses the latest definition" do
              replacement.upcase
            end
            let(:title) { "paid" }; let(:another) { create(:customer) }
            it "keeps two helpers on one line separate" do
              title.upcase
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/customer.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/customer.rbs", "class Customer\n  def badge: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/customer_spec\.rb/)
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/customer_spec\.rb:6:/, findings.first)
      end
    end
  end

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

  def test_only_the_argument_passed_by_a_spec_contradicts_a_draft
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(value) = value.to_s\nend\n")
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "uses a string" do
              ParcelProbe.label("ok")
            end
            it "also accepts nil" do
              ParcelProbe.label(nil)
            end
            context "with a method" do
              let(:replaced) { nil }
              def replaced = "paid"
              it("uses the method") { ParcelProbe.label(replaced) }
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        existing = nil
        check = lambda do |type, listed: false|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.label: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          other = out.string.lines.grep(/\[(?:error|warning)\]/).reject { _1.start_with?("spec/parcel_probe_spec.rb:") }.sort
          existing ||= other
          assert_equal existing, other
          # Explicit sources can also appear in the evidence report for a
          # hand declaration. Compare all diagnostics and reviews separately.
          evidence, findings = out.string.lines.grep(/parcel_probe_spec\.rb/).partition do |line|
            line.start_with?("sig/hand/parcel_probe.rbs:") && line.include?("the value has no type at spec/parcel_probe_spec.rb:12")
          end
          assert_equal(listed ? 1 : 0, evidence.size, evidence.join)
          findings
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:7:/, findings.first)
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'spec'\nend\n")
        assert_equal findings, check.call("String", listed: true)
        assert_empty check.call("String?", listed: true)
      end
    end
  end
end
