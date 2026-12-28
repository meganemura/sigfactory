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
              meter.label(missing)
            end
            def reading = ParcelMeter.new
            attr_reader :reading
            test "replaced helper" do
              @reading = "paid"
              reading.upcase
            end
            def missing = nil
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
        assert_equal 2, findings.size, findings.join
        assert_match(/parcel_meter_test\.rb:6:/, findings.first)
        assert_match(/parcel_meter_test\.rb:7:/, findings.last)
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

  def test_a_test_helper_can_expose_a_literal_integer
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[app/services sig/hand])
        File.write("app/services/parcel_meter.rb", "class ParcelMeter\n  def self.label(value) = value.to_s\nend\n")
        File.write("test/parcel_meter_test.rb", <<~RUBY)
          require "test_helper"
          class ParcelMeterTest < ActiveSupport::TestCase
            def count = 12
            test "labels" do
              ParcelMeter.label(count)
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def self.label: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          assert_empty out.string.lines.grep(/app_extension_test\.rb:/) if type == "String"
          out.string.lines.grep(/parcel_meter_test\.rb/)
        end
        assert_empty check.call("12")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/parcel_meter_test\.rb:5:/, findings.first)
        probes = File.expand_path("probes/minitest-helpers", __dir__)
        original = File.read("test/parcel_meter_test.rb")
        %w[singleton_setup inherited_setup registered_setup].each do |name|
          FileUtils.cp(File.join(probes, "parcel_meter.rb"), "app/services/parcel_meter.rb") if name == "registered_setup"
          probe = File.expand_path("probes/minitest-helpers/#{name}.rb", __dir__)
          File.write("test/parcel_meter_test.rb", original + File.read(probe))
          FileUtils.mv("sig/hand/parcel_meter.rbs", "previous-draft.txt")
          _, _, err = Shop.sigfactory(dir, "rbs")
          assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
          # The checker can already warn about the singleton definitions.
          baseline = check.call("untyped")
          assert_empty baseline.grep(/parcel_meter_test\.rb:5:/)
          assert_equal baseline, check.call("String")
        end
        File.write("test/parcel_meter_test.rb", original)
        extension = File.read(File.join(probes, "app_extension.rb"))
        %w[parcel_meter indirect_install].each do |source|
          FileUtils.cp(File.join(probes, "#{source}.rb"), "app/services/parcel_meter.rb")
          code = source == "indirect_install" ? extension.sub("install(tap {})", "dispatch(tap {})") : extension
          File.write("test/app_extension_test.rb", code)
          FileUtils.mv("sig/hand/parcel_meter.rbs", "previous-draft.txt")
          _, _, err = Shop.sigfactory(dir, "rbs")
          assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
          check.call("String")
        end
      end
    end
  end

  def test_setup_can_extend_the_test_instance_before_a_literal_helper_call
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[app/services sig/hand])
        File.write("app/services/parcel_meter.rb", "class ParcelMeter\n  def self.label(value) = value.to_s\nend\n")
        probe = File.expand_path("probes/minitest-helpers/extended_setup.rb", __dir__)
        FileUtils.cp(probe, "test/extended_meter_test.rb")
        installer = File.expand_path("probes/minitest-helpers/external_install.rb", __dir__)
        File.write("test/extended_meter_test.rb", File.read(installer), mode: "a")
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
        File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def self.label: (String) -> String\nend\n")
        out = StringIO.new
        errors = StringIO.new
        refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
        assert_empty out.string.lines.grep(/extended_meter_test\.rb:/)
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
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(value) = value.to_s\n  def render(value) = value.to_s\nend\n")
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
            let(:parcel) { ParcelProbe.new }
            it "renders a label" do
              parcel.render("ok")
              parcel.render(nil)
            end
            context "with a replacement" do
              let(:parcel) { "replacement" }
              it("uses a string") { parcel.upcase }
            end
            let(:missing) { nil }
            it "also accepts a missing label" do
              parcel.render(missing)
            end
            context "with a name" do
              let(:missing) { "paid" }
              it("uses a string") { ParcelProbe.label(missing) }
            end
            context "with a replacement in the same group" do
              let(:another) { nil }
              let(:another) { "paid" }
              it("uses the latest definition") { ParcelProbe.label(another) }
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
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.label: (#{type}) -> String\n  def render: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          other = out.string.lines.grep(/\[(?:error|warning)\]/).reject { _1.start_with?("spec/parcel_probe_spec.rb:") }.sort
          existing ||= other
          assert_equal existing, other
          # Explicit sources can also appear in the evidence report for a
          # hand declaration. Compare all diagnostics and reviews separately.
          evidence, findings = out.string.lines.grep(/parcel_probe_spec\.rb/).partition do |line|
            line.start_with?("sig/hand/parcel_probe.rbs:") && line.include?("the value has no type at spec/parcel_probe_spec.rb:")
          end
          assert_equal(listed ? 1 : 0, evidence.size, evidence.join)
          findings
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 3, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:7:/, findings.first)
        assert_match(/parcel_probe_spec\.rb:12:/, findings[1])
        assert_match(/parcel_probe_spec\.rb:20:/, findings.last)
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'spec'\nend\n")
        assert_equal findings, check.call("String", listed: true)
        assert_empty check.call("String?", listed: true)
      end
    end
  end

  def test_a_symbol_from_a_let_is_checked_against_the_draft_literal
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(value) = value.to_s\nend\n")
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            let(:status) { :paid }
            it("labels the payment") { ParcelProbe.label(status) }
            let(:package) { ParcelProbe.new }
            it "replaces the constructor with a string" do
              allow(ParcelProbe).to receive_messages(new: "paid")
              package.upcase
            end
            context "when open" do
              let(:status) { :open }
              it("labels the order") { ParcelProbe.label(status) }
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.label: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        assert_empty check.call(":paid | :open")
        findings = check.call(":open")
        assert_equal 1, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:4:/, findings.first)
      end
    end
  end

  def test_only_the_immediate_stub_of_a_draft_result_needs_review
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(key = 'x') = key\n  def self.other = 'open'\n  def note = 'sent'\nend\n")
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\nrequire 'rspec/expectations'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "uses nil" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            it "uses a boolean" do
              allow(ParcelProbe).to receive(:label).and_return(false)
              ParcelProbe.label
            end
            it "passes the matching argument" do
              allow(ParcelProbe).to receive(:label).with("box").and_return(nil)
              ParcelProbe.label("box")
            end
            it "passes another argument" do
              allow(ParcelProbe).to receive(:label).with("box").and_return(nil)
              ParcelProbe.label("letter")
            end
            it "passes a literal to an unrestricted stub" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label("letter")
            end
            it "calls another method to build the argument" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label("letter".upcase)
            end
            it "uses a replacement on a local object" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:note).and_return(nil)
              parcel.note
            end
            it "reads a different object" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:note).and_return(nil)
              ParcelProbe.new.note
            end
            it "asserts on the immediate result" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              expect(ParcelProbe.label).to eq(nil)
            end
            context "without a label" do
              it "uses the stub" do
                allow(ParcelProbe).to receive(:label).and_return(nil)
                ParcelProbe.label
              end
              it "calls another method" do
                allow(ParcelProbe).to receive(:label).and_return(nil)
                ParcelProbe.other
              end
            end
            it "does not run the expectation block here" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              expect { ParcelProbe.label }
            end
            it "uses a string" do
              allow(ParcelProbe).to receive(:label).and_return("ok")
              ParcelProbe.label
            end
            it "replaces another method" do
              allow(ParcelProbe).to receive(:other).and_return(nil)
              ParcelProbe.label
            end
            it "does not use the replacement" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
            end
            it "changes the replacement" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              allow(ParcelProbe).to receive(:label).and_return("ok")
              ParcelProbe.label
            end
            it "has skipped metadata", skip: true do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            context "not run", skip: true do
              it "is skipped" do
                allow(ParcelProbe).to receive(:label).and_return(nil)
                ParcelProbe.label
              end
            end
            it "reads only conditionally" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label if false
            end
            it "wraps the read in a block" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              proc { ParcelProbe.label }
            end
            it "constructs another receiver" do
              allow(ParcelProbe.new).to receive(:note).and_return(nil)
              ParcelProbe.new.note
            end
          end
          RSpec.describe skip: true do
            it "has only group metadata" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.label: (?String) -> #{type}\n  def note: () -> #{type}\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        findings = check.call("String")
        assert_equal 7, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.label.*nil.*String/, findings.first)
        assert_match(/parcel_probe_spec\.rb:8: Review ::ParcelProbe\.label.*bool.*String/, findings[1])
        assert_match(/parcel_probe_spec\.rb:12: Review ::ParcelProbe\.label.*nil/, findings[2])
        assert_match(/parcel_probe_spec\.rb:20: Review ::ParcelProbe\.label.*nil/, findings[3])
        assert_match(/parcel_probe_spec\.rb:29: Review ::ParcelProbe#note.*nil/, findings[4])
        assert_match(/parcel_probe_spec\.rb:38: Review ::ParcelProbe\.label.*nil/, findings[5])
        assert_match(/parcel_probe_spec\.rb:43: Review ::ParcelProbe\.label.*nil/, findings[6])
        optional = check.call("String?")
        assert_equal 1, optional.size, optional.join
        assert_match(/parcel_probe_spec\.rb:8: Review ::ParcelProbe\.label.*bool.*String\?/, optional.first)
        assert_empty check.call("(String | bool | nil)")
        assert_empty check.call("untyped")
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'spec'\nend\n")
        assert_equal findings, check.call("String")
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = false\n")
        assert_empty check.call("String")
      end
    end
  end
end
