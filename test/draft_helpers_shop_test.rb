# frozen_string_literal: true

# The reporting tools run without the Shop bundle. Keep examples that
# boot Shop in the test matrix that installs it.
require "test_helper"
require "stringio"
load File.expand_path("../bin/check-hand", __dir__) unless defined?(CheckHand)

class DraftHelpersShopTest < Minitest::Test
  def test_an_rspec_replacement_is_read_at_method_entry
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_probe.rb", <<~RUBY)
          class ParcelProbe
            def self.status = "paid"
            def self.summary = status.to_s
            def self.later
              to_s
              status.to_s
            end
            def self.conditional
              status if false
            end
            def label = "paid"
            def format_label
              value = label
              value.to_s
            end
            def explicit_label
              return self.label
            end
            def rendered
              label.to_s.strip
            end
            def delayed
              to_s
              label.to_s.strip
            end
            def optional_label
              label if false
            end
          end
        RUBY
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\nrequire 'rspec/expectations'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "reads the replacement before formatting it" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return(nil)
              expect(parcel.format_label).to eq("")
            end
            it "returns the replacement from self" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return(nil)
              parcel.explicit_label
            end
            it "may skip the call" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return(nil)
              parcel.optional_label
            end
            it "reads another instance" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return(nil)
              ParcelProbe.new.format_label
            end
            it "returns a matching value" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return("paid")
              parcel.format_label
            end
            it "returns the immediately assigned value" do
              status = nil
              allow(ParcelProbe).to receive(:status).and_return(status)
              ParcelProbe.status
            end
            it "returns a compatible saved string" do
              status = "paid"
              allow(ParcelProbe).to receive(:status).and_return(status)
              ParcelProbe.status
            end
            it "changes the saved value" do
              status = nil
              status = "paid"
              allow(ParcelProbe).to receive(:status).and_return(status)
              ParcelProbe.status
            end
            it "reads the receiver before calling its methods" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return(nil)
              parcel.rendered
            end
            it "runs other code before the receiver" do
              parcel = ParcelProbe.new
              allow(parcel).to receive(:label).and_return(nil)
              parcel.delayed
            end
            it "uses a class replacement at method entry" do
              allow(ParcelProbe).to receive(:status).and_return(nil)
              ParcelProbe.summary
            end
            it "may skip the replacement" do
              allow(ParcelProbe).to receive(:status).and_return(nil)
              ParcelProbe.conditional
            end
            it "does other work first" do
              allow(ParcelProbe).to receive(:status).and_return(nil)
              ParcelProbe.later
            end
            it "allows the promised string" do
              allow(ParcelProbe).to receive(:status).and_return("paid")
              ParcelProbe.summary
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.status: () -> #{type}\n  def label: () -> #{type}\n  def format_label: () -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 5, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:10: Review ::ParcelProbe#label.*nil.*String/, findings[1])
        assert_match(/parcel_probe_spec\.rb:30: Review ::ParcelProbe\.status.*nil.*String/, findings[2])
        assert_match(/parcel_probe_spec\.rb:46: Review ::ParcelProbe#label.*nil.*String/, findings[3])
        assert_match(/parcel_probe_spec\.rb:55: Review ::ParcelProbe\.status.*nil.*String/, findings.last)
        assert_match(/parcel_probe_spec\.rb:5: Review ::ParcelProbe#label.*nil.*String/, findings.first)

        File.write("spec/parcel_probe_spec.rb", <<~SPEC)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "reads a class replacement" do
              allow(ParcelProbe).to receive_messages(status: nil, summary: "paid")
              ParcelProbe.status
            end
            it "reads an instance replacement" do
              parcel = ParcelProbe.new
              allow(parcel).to receive_messages(format_label: "paid", label: nil)
              parcel.label
            end
            it "ignores unused values" do
              allow(ParcelProbe).to receive_messages(status: "paid", summary: nil)
              ParcelProbe.status
            end
            it "uses the last replacement" do
              allow(ParcelProbe).to receive(:status).and_return("paid")
              allow(ParcelProbe).to receive(:status).and_return(nil)
              ParcelProbe.status
            end
            it "ignores the superseded replacement" do
              allow(ParcelProbe).to receive(:status).and_return(nil)
              allow(ParcelProbe).to receive(:status).and_return("paid")
              ParcelProbe.status
            end
            it "replaces an instance method on the constructed class" do
              parcel = ParcelProbe.new
              allow_any_instance_of(ParcelProbe).to receive(:label).and_return(nil)
              parcel.label
            end
            it "accepts the promised instance result" do
              parcel = ParcelProbe.new
              allow_any_instance_of(ParcelProbe).to receive(:label).and_return("paid")
              parcel.label
            end
          end
        SPEC
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 4, findings.size, findings.join
        assert_match(/Review ::ParcelProbe\.status.*nil.*String/, findings.first)
        assert_match(/Review ::ParcelProbe#label.*nil.*String/, findings[1])
        assert_match(/parcel_probe_spec\.rb:18: Review ::ParcelProbe\.status.*nil/, findings[2])
        assert_match(/parcel_probe_spec\.rb:28: Review ::ParcelProbe#label.*nil/, findings.last)
      end
    end
  end

  def test_a_memoized_factory_can_expose_a_draft_argument
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n")
        FileUtils.mkdir_p(%w[spec test/factories sig/hand])
        File.write("app/models/customer.rb", "\nclass Customer\n  def badge(value) = value.to_s\nend\n", mode: "a")
        FileUtils.mkdir_p(%w[app/helpers spec/helpers])
        File.write("app/helpers/customer_helper.rb", <<~RUBY)
          module CustomerHelper
            def caption(customer, value)
              if customer.badge(value)
                "yes"
              else
                "no"
              end
            end
            def later(customer, value)
              return "no" unless value
              customer.badge(value)
            end
          end
        RUBY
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
          require "rspec/mocks"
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
        File.write("spec/helpers/customer_spec.rb", <<~RUBY)
          require "rails_helper"
          describe CustomerHelper, type: :helper do
            let(:buyer) { create(:customer) }
            it "reads the replacement in the condition" do
              allow_any_instance_of(Customer).to receive(:badge).and_return(nil)
              helper.caption(buyer, nil)
            end
            it "allows the promised value" do
              allow_any_instance_of(Customer).to receive(:badge).and_return("paid")
              helper.caption(buyer, nil)
            end
            it "may return before the read" do
              allow_any_instance_of(Customer).to receive(:badge).and_return(nil)
              helper.later(buyer, nil)
            end
            let(:viewer) { create(:customer) }
            it "passes two memoized objects" do
              allow_any_instance_of(Customer).to receive(:badge).and_return(nil)
              expect(helper.caption(buyer, viewer)).to eq("no")
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/customer.rbs"), err
        check = lambda do |type, path = "spec/customer_spec.rb", result = "String"|
          File.write("sig/hand/customer.rbs", "class Customer\n  def badge: (#{type}) -> #{result}\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.select { _1.include?(path) }
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/customer_spec\.rb:6:/, findings.first)
        File.write("spec/customer_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe Customer do
            it "reads a replacement on a factory result" do
              shopper = create(:customer)
              allow(shopper).to receive(:badge).and_return(nil)
              shopper.badge("paid")
            end
            it "reads the right value" do
              shopper = create(:customer)
              allow(shopper).to receive(:badge).and_return("paid")
              shopper.badge("paid")
            end
            it "reads a different customer" do
              shopper = create(:customer)
              allow(shopper).to receive(:badge).and_return(nil)
              Customer.new.badge("paid")
            end
            let(:buyer) { create(:customer) }
            it "reads an instance replacement through a memoized factory" do
              allow_any_instance_of(Customer).to receive(:badge).and_return(nil)
              buyer.badge("paid")
            end
            it "accepts the promised result on the memoized factory" do
              allow_any_instance_of(Customer).to receive(:badge).and_return("paid")
              buyer.badge("paid")
            end
          end
        RUBY
        replacements = check.call("String")
        assert_equal 2, replacements.size, replacements.join
        assert_match(/customer_spec\.rb:5: Review ::Customer#badge.*nil.*String/, replacements.first)
        assert_match(/customer_spec\.rb:20: Review ::Customer#badge.*nil.*String/, replacements.last)
        notes = check.call("untyped", "spec/helpers/customer_spec.rb")
        assert_equal 2, notes.size, notes.join
        assert_match(/customer_spec\.rb:5: Review ::Customer#badge.*nil/, notes.first)
        assert_match(/customer_spec\.rb:18: Review ::Customer#badge.*nil/, notes.last)
        assert_empty check.call("untyped", "spec/helpers/customer_spec.rb", "String?")
      end
    end
  end

  def test_replaced_helpers_do_not_contradict_a_string_draft
    Shop.require!(self)
    probes = File.expand_path("probes/minitest-helpers", __dir__)
    source = ->(name) { File.read(File.join(probes, "#{name}.rb")) }
    examples = [
      ["parcel_meter", "extended_setup", "external_install"],
      ["parcel_meter", "app_extension"],
      ["indirect_install", "app_extension"],
      ["parcel_meter", "dynamic_lookup"],
      *%w[singleton_setup inherited_setup registered_setup].map { ["parcel_meter", "shared_meter", _1] }
    ]
    examples.each do |service, *tests|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        Dir.chdir(dir) do
          File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
          File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
          FileUtils.mkdir_p(%w[app/services sig/hand])
          File.write("app/services/parcel_meter.rb", source.call(service))
          code = tests.map(&source).join("\n")
          code = code.sub("install(tap {})", "dispatch(tap {})") if service == "indirect_install"
          File.write("test/meter_test.rb", code)
          _, _, err = Shop.sigfactory(dir, "rbs")
          assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
          check = lambda do |type|
            File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def self.label: (#{type}) -> String\nend\n")
            out = StringIO.new
            errors = StringIO.new
            refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
            out.string.lines.grep(/test\/meter_test\.rb:/)
          end
          # Existing warnings on the definitions are independent of the
          # draft. The draft must add no finding on a helper's use.
          baseline = check.call("untyped")
          assert_empty baseline.grep(/Cannot pass|ArgumentTypeMismatch/), tests.join(", ")
          assert_equal baseline, check.call(tests.include?("dynamic_lookup") ? "String?" : "String"), tests.join(", ")
        end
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

  def test_a_stub_result_is_passed_to_a_keyword_draft_argument
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_source.rb", "class ParcelSource\n  def self.label = 'paid'\nend\n")
        File.write("app/services/parcel_probe.rb", <<~RUBY)
          class ParcelProbe
            def self.render(value:, prefix: nil) = value.to_s
          end
        RUBY
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\nrequire 'rspec/expectations'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "passes the result by name" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.render(prefix: "order", value: ParcelSource.label)
            end
            it "passes the saved result by name" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              ParcelProbe.render(value: label)
            end
            it "allows a nil prefix" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.render(prefix: ParcelSource.label, value: "paid")
            end
            it "replaces the keyword with a splat" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.render(value: ParcelSource.label, **{value: "paid"})
            end
            it "passes a saved result with omitted keyword value" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              value = ParcelSource.label
              ParcelProbe.render(value:)
            end
            it "allows the omitted prefix value to be nil" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              prefix = ParcelSource.label
              ParcelProbe.render(value: "paid", prefix:)
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.render: (value: #{type}, ?prefix: String?) -> untyped\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        findings = check.call("String")
        assert_equal 3, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:5: Review ::ParcelProbe\.render.*nil.*ParcelSource\.label.*String/, findings.first)
        assert_match(/parcel_probe_spec\.rb:10: Review ::ParcelProbe\.render.*nil.*ParcelSource\.label.*String/, findings[1])
        assert_match(/parcel_probe_spec\.rb:23: Review ::ParcelProbe\.render.*nil.*ParcelSource\.label.*String/, findings.last)
        assert_empty check.call("String?")
        assert_empty check.call("untyped")

        # The same replacement can contradict two independent claims.
        # A nullable prefix accepts nil even when the source promises String.
        File.write("sig/hand/parcel_source.rbs", "class ParcelSource\n  def self.label: () -> String\nend\n")
        both = check.call("String")
        arguments, results = both.partition { _1.include?("Review ::ParcelProbe.render.") }
        assert_equal findings, arguments
        # The splat replaces the keyword only after the stub has been read.
        assert_equal 6, results.size, results.join
        assert_match(/:17: Review ::ParcelSource\.label/, results[3])
        assert results.all? { _1.include?("Review ::ParcelSource.label.") }
        assert_equal results, check.call("String?")
      end
    end
  end

  def test_a_stub_result_is_passed_to_a_positional_draft_argument
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_source.rb", "class ParcelSource\n  def self.label = 'paid'\nend\n")
        File.write("app/services/parcel_probe.rb", <<~RUBY)
          class ParcelProbe
            def self.label = "paid"
            def self.other = "other"
            def self.pair(prefix, middle = "default", value) = value.to_s
            def self.render(value) = value.to_s
          end
        RUBY
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\nrequire 'rspec/expectations'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "passes the replacement" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.render(ParcelProbe.label)
            end
            it "passes another result" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.render(ParcelProbe.other)
            end
            it "passes the right type" do
              allow(ParcelProbe).to receive(:label).and_return("paid")
              ParcelProbe.render(ParcelProbe.label)
            end
            it "converts the result" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.render(ParcelProbe.label.to_s)
            end
            it "takes a label from a separate source" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.render(ParcelSource.label)
            end
            it "does not use the replacement on a different source" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.render(ParcelProbe.label)
            end
            it "passes the saved replacement" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              ParcelProbe.render(label)
            end
            it "overwrites the saved result" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              label = "paid"
              ParcelProbe.render(label)
            end
            it "does not pass the saved result" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              ParcelProbe.render("paid")
            end
            it "passes a replacement as the second argument" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.pair("order", ParcelSource.label)
            end
            it "allows nil in the first position" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.pair(ParcelSource.label, "paid")
            end
            it "passes the saved replacement after a literal" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              ParcelProbe.pair("order", label)
            end
            it "allows the saved replacement in the first position" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              ParcelProbe.pair(label, "paid")
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        generated = File.binread("sig/sigfactory/parcel_probe.rbs")
        check = lambda do |type, pair = "String?, #{type}"|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.render: (#{type}) -> untyped\n  def self.pair: (#{pair}) -> untyped\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        findings = check.call("String")
        assert_equal 5, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:5: Review ::ParcelProbe\.render.*nil.*String/, findings.first)
        assert_match(/parcel_probe_spec\.rb:21: Review ::ParcelProbe\.render.*nil.*ParcelSource\.label.*String/, findings[1])
        assert_match(/parcel_probe_spec\.rb:30: Review ::ParcelProbe\.render.*nil.*ParcelSource\.label.*String/, findings[2])
        assert_match(/parcel_probe_spec\.rb:45: Review ::ParcelProbe\.pair.*nil.*ParcelSource\.label.*String/, findings[3])
        assert_match(/parcel_probe_spec\.rb:54: Review ::ParcelProbe\.pair.*nil.*ParcelSource\.label.*String/, findings.last)
        # With two arguments the second fills the trailing parameter.
        assert_equal findings.take(3), check.call("String", "String?, ?String, String?")
        assert_empty check.call("String?")
        assert_empty check.call("untyped")
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'spec'\nend\n")
        # With explicit spec paths the hand report also names the calls
        # whose ordinary return types are unknown. Keep this evidence.
        evidence, listed = check.call("String").partition { _1.start_with?("sig/hand/parcel_probe.rbs:") }
        assert_equal 3, evidence.size, evidence.join
        evidence.each { assert_includes _1, "the value has no type at spec/parcel_probe_spec.rb:" }
        assert_equal findings, listed
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "checks the saved value before matching" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              expect(ParcelProbe.render(label)).to eq("")
            end
            it "does not assume the expectation block runs" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              expect { ParcelProbe.render(label) }.not_to raise_error
            end
            it "converts the saved value before matching" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              label = ParcelSource.label
              expect(ParcelProbe.render(label.to_s)).to eq("")
            end
          end
        RUBY
        saved = check.call("String")
        assert_equal 1, saved.size, saved.join
        assert_match(/parcel_probe_spec\.rb:6: Review ::ParcelProbe\.render.*nil.*ParcelSource\.label/, saved.first)
        assert_empty check.call("String?")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "supplies the optional argument" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.pair("order", ParcelSource.label, "paid")
            end
            it "omits the optional argument" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.pair("order", ParcelSource.label)
            end
          end
        RUBY
        supplied = check.call("String", "String, ?String, String?")
        assert_equal 1, supplied.size, supplied.join
        assert_match(/parcel_probe_spec\.rb:5: Review ::ParcelProbe\.pair.*nil/, supplied.first)
        omitted = check.call("String", "String, ?String?, String")
        assert_equal 1, omitted.size, omitted.join
        assert_match(/parcel_probe_spec\.rb:9: Review ::ParcelProbe\.pair.*nil/, omitted.first)
        assert_empty check.call("String", "String, ?String?, String?")
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'spec'\nend\n")
        listed = check.call("String", "String, ?String?, String").grep(/^spec\//)
        assert_equal omitted, listed
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "passes a positional hash after the replacement" do
              allow(ParcelSource).to receive(:label).and_return(nil)
              ParcelProbe.pair("order", ParcelSource.label, tag: "paid")
            end
          end
        RUBY
        assert_empty check.call("String", "String, ?String?, Hash[Symbol, String]")
        conflicts = check.call("String", "String, ?String, Hash[Symbol, String]")
        assert_equal 1, conflicts.size, conflicts.join
        assert_match(/parcel_probe_spec\.rb:5: Review ::ParcelProbe\.pair.*nil/, conflicts.first)
        assert_equal generated, File.binread("sig/sigfactory/parcel_probe.rbs")
      end
    end
  end

  def test_a_replacement_can_contradict_a_literal_draft
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_probe.rb", <<~RUBY)
          class ParcelProbe
            def self.state = :open
            def self.code = 1
            def self.ready = true
            def self.label = "paid"
          end
        RUBY
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\nrequire 'rspec/expectations'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe, type: :model do
            it "changes the status" do
              allow(ParcelProbe).to receive(:state).and_return(:paid)
              ParcelProbe.state
            end
            it "changes the code" do
              allow(ParcelProbe).to receive(:code).and_return(2)
              ParcelProbe.code
            end
            it "changes the flag" do
              allow(ParcelProbe).to receive(:ready).and_return(false)
              ParcelProbe.ready
            end
            it "changes the label" do
              allow(ParcelProbe).to receive(:label).and_return("open")
              ParcelProbe.label
            end
          end
          RSpec.describe ParcelProbe do
            before { skip "disabled" }
            it "never reads a replacement after a skip" do
              allow(ParcelProbe).to receive(:label).and_return("open")
              ParcelProbe.label
            end
          end
          RSpec.describe ParcelProbe, type: :model, skip: true do
            it "does not use this replacement" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        FileUtils.cp_r("sig", "before")
        check = lambda do |types, saved: nil|
          methods = %w[state code ready label].zip(types).map { |name, type| "  def self.#{name}: () -> #{type}" }
          File.write("sig/hand/parcel_probe.rbs", (["class ParcelProbe"] + methods + ["end"]).join("\n") + "\n")
          out = StringIO.new
          errors = StringIO.new
          status = CheckHand.run(dir, out, errors, saved:)
          refute_equal 2, status, out.string + errors.string
          assert_includes errors.string, "new diagnostics against saved signatures" if saved
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        findings = check.call([":open", "1", "true", '"paid"'])
        assert_equal 4, findings.size, findings.join
        %w[state code ready label].each_with_index do |name, i|
          assert_match(/parcel_probe_spec\.rb:#{4 + 4 * i}: Review ::ParcelProbe\.#{name}\./, findings[i])
        end
        assert_empty check.call(["(:open | :paid)", "(1 | 2)", "(true | false)", '("paid" | "open")'])
        flags = check.call(%w[Symbol Integer TrueClass String])
        assert_equal 1, flags.size, flags.join
        assert_match(/Review ::ParcelProbe\.ready\..*TrueClass/, flags.first)
        assert_empty check.call(%w[Symbol Integer ::FalseClass String])
        assert_empty check.call(%w[Symbol Integer bool String])
        assert_equal findings, check.call([":open", "1", "true", '"paid"'], saved: "before")
        assert_empty check.call(%w[Symbol Integer bool String], saved: "before")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "has no code" do
              allow(ParcelProbe).to receive(:code).and_return(nil)
              ParcelProbe.code
            end
            it "returns an integer" do
              allow(ParcelProbe).to receive(:code).and_return(2)
              ParcelProbe.code
            end
            it "returns a float" do
              allow(ParcelProbe).to receive(:code).and_return(2.5)
              ParcelProbe.code
            end
          end
        RUBY
        numbers = check.call(%w[Symbol Numeric bool String])
        assert_equal 1, numbers.size, numbers.join
        assert_match(/Review ::ParcelProbe\.code.*nil.*Numeric/, numbers.first)
        assert_empty check.call(%w[Symbol Numeric? bool String])
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "returns a nil element" do
              allow(ParcelProbe).to receive(:label).and_return(["paid", nil])
              ParcelProbe.label
            end
            it "returns an empty array" do
              allow(ParcelProbe).to receive(:label).and_return([])
              ParcelProbe.label
            end
            it "returns strings" do
              allow(ParcelProbe).to receive(:label).and_return(["paid"])
              ParcelProbe.label
            end
          end
        RUBY
        elements = check.call(%w[Symbol Integer bool Array[String]], saved: "before")
        assert_equal 1, elements.size, elements.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.label.*nil.*Array\[String\]/, elements.first)
        assert_empty check.call(%w[Symbol Integer bool Array[String?]], saved: "before")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "returns a nil value" do
              allow(ParcelProbe).to receive(:label).and_return({ state: nil })
              ParcelProbe.label
            end
            it "returns a string key" do
              allow(ParcelProbe).to receive(:label).and_return({ "state" => "paid" })
              ParcelProbe.label
            end
            it "returns a matching entry" do
              allow(ParcelProbe).to receive(:label).and_return({ state: "paid" })
              ParcelProbe.label
            end
            it "returns a hash without braces" do
              allow(ParcelProbe).to receive(:label).and_return(state: nil)
              ParcelProbe.label
            end
            it "returns a matching hash without braces" do
              allow(ParcelProbe).to receive(:label).and_return(state: "paid")
              ParcelProbe.label
            end
          end
        RUBY
        entries = check.call(["Symbol", "Integer", "bool", "Hash[Symbol, String]"])
        assert_equal 3, entries.size, entries.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.label.*nil.*Hash\[Symbol, String\]/, entries.first)
        assert_match(/parcel_probe_spec\.rb:8: Review ::ParcelProbe\.label.*String.*Hash\[Symbol, String\]/, entries[1])
        assert_match(/parcel_probe_spec\.rb:16: Review ::ParcelProbe\.label.*nil.*Hash\[Symbol, String\]/, entries.last)
        assert_empty check.call(["Symbol", "Integer", "bool", "Hash[Symbol | String, String?]"])
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "omits the second item" do
              allow(ParcelProbe).to receive(:label).and_return(["paid"])
              ParcelProbe.label
            end
            it "supplies the wrong second item" do
              allow(ParcelProbe).to receive(:label).and_return(["paid", nil])
              ParcelProbe.label
            end
            it "omits the required key" do
              allow(ParcelProbe).to receive(:label).and_return({ size: 2 })
              ParcelProbe.label
            end
            it "supplies an invalid optional value" do
              allow(ParcelProbe).to receive(:label).and_return({ state: "paid", size: nil })
              ParcelProbe.label
            end
            it "omits an optional key" do
              allow(ParcelProbe).to receive(:label).and_return({ state: "paid" })
              ParcelProbe.label
            end
            it "keeps the declared order" do
              allow(ParcelProbe).to receive(:label).and_return(["paid", 1])
              ParcelProbe.label
            end
          end
        RUBY
        shapes = check.call(["Symbol", "Integer", "bool", "([String, Integer] | { state: String, ?size: Integer })"])
        assert_equal 4, shapes.size, shapes.join
        assert_equal %w[4 8 12 16], shapes.map { _1[/parcel_probe_spec\.rb:(\d+): Review/, 1] }
        assert_empty check.call(["Symbol", "Integer", "bool", "([String] | [String, Integer?] | { ?state: String, ?size: Integer? })"])
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "returns a missing label in a list" do
              allow(ParcelProbe).to receive(:label).and_return([{ label: nil }])
              ParcelProbe.label
            end
            it "returns a present label in a list" do
              allow(ParcelProbe).to receive(:label).and_return([{ label: "paid" }])
              ParcelProbe.label
            end
            it "returns an empty list" do
              allow(ParcelProbe).to receive(:label).and_return([])
              ParcelProbe.label
            end
            it "returns a saved list with a missing label" do
              labels = [{ label: nil }]
              allow(ParcelProbe).to receive(:label).and_return(labels)
              ParcelProbe.label
            end
            it "may change the list before replacing the method" do
              labels = [{ label: nil }]
              labels.clear
              allow(ParcelProbe).to receive(:label).and_return(labels)
              ParcelProbe.label
            end
          end
        RUBY
        nested = check.call(["Symbol", "Integer", "bool", "Array[{ label: String }]"], saved: "before")
        assert_equal 2, nested.size, nested.join
        assert_match(/parcel_probe_spec\.rb:17: Review ::ParcelProbe\.label/, nested.last)
        assert_includes nested.first, "Array[Hash[Symbol, nil]]"
        assert_empty check.call(["Symbol", "Integer", "bool", "Array[{ label: String? }]"], saved: "before")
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
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(key = 'x') = key\n  def self.tag(options = {}, key: nil, size: 0) = key || options.fetch(:key, 'open')\n  def self.render(value) = value.to_s\n  def self.other = 'open'\n  def note = 'sent'\nend\n")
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
            it "keeps the immediate result for an assertion" do
              allow(ParcelProbe).to receive(:label).with("box").and_return(nil)
              result = ParcelProbe.label("box")
              expect(result).to be_nil
            end
            it "can skip a conditional assignment" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              result = ParcelProbe.label if false
            end
            it "does not read the first stub after replacing it" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              allow(ParcelProbe).to receive(:label).and_return("paid")
              result = ParcelProbe.label
            end
            it "uses the first of two results" do
              allow(ParcelProbe).to receive(:label).and_return(nil, "sent")
              ParcelProbe.label
            end
            it "reads two consecutive results" do
              allow(ParcelProbe).to receive(:label).and_return("sent", nil)
              ParcelProbe.label
              ParcelProbe.label
            end
            it "never reads the second value" do
              allow(ParcelProbe).to receive(:label).and_return("sent", nil)
              ParcelProbe.label
            end
            it "replaces the stub before the second call" do
              allow(ParcelProbe).to receive(:label).and_return("sent", nil)
              ParcelProbe.label
              allow(ParcelProbe).to receive(:label).and_return("sent")
              ParcelProbe.label
            end
            it "expects a message and sets its result" do
              expect(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            it "expects a matching result" do
              expect(ParcelProbe).to receive(:label).and_return("sent")
              ParcelProbe.label
            end
            it "expects a message with no draft" do
              expect(ParcelProbe).to receive(:other).and_return(nil)
              ParcelProbe.other
            end
            it "returns a literal list" do
              allow(ParcelProbe).to receive(:label).and_return(["sent"])
              ParcelProbe.label
            end
            it "returns a literal mapping" do
              allow(ParcelProbe).to receive(:label).and_return({ sent: 1 })
              ParcelProbe.label
            end
            it "builds an element by calling a method" do
              allow(ParcelProbe).to receive(:label).and_return([ParcelProbe.other])
              ParcelProbe.label
            end
            specify "a missing label" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            example do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            xit "does not run a skipped example" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            it "uses skip metadata", skip: true do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.label
            end
            it "passes the result to a method without a draft" do
              allow(ParcelProbe).to receive(:label).and_return(nil)
              ParcelProbe.render(ParcelProbe.label)
            end
            it "expects one message with a replacement" do
              expect(ParcelProbe).to receive(:label).once.and_return(nil)
              ParcelProbe.label
            end
            it "expects one message with a matching result" do
              expect(ParcelProbe).to receive(:label).once.and_return("paid")
              ParcelProbe.label
            end
            it "does not use a replacement for another message" do
              expect(ParcelProbe).to receive(:other).once.and_return(nil)
              ParcelProbe.label
            end
          end
          RSpec.describe ParcelProbe do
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
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.label: (?String) -> #{type}\n  def self.tag: (?untyped, ?key: untyped, ?size: untyped) -> #{type}\n  def note: () -> #{type}\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), out.string + errors.string
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        findings = check.call("String")
        assert_equal 17, findings.size, findings.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.label.*nil.*String/, findings.first)
        assert_match(/parcel_probe_spec\.rb:8: Review ::ParcelProbe\.label.*bool.*String/, findings[1])
        assert_match(/parcel_probe_spec\.rb:12: Review ::ParcelProbe\.label.*nil/, findings[2])
        assert_match(/parcel_probe_spec\.rb:20: Review ::ParcelProbe\.label.*nil/, findings[3])
        assert_match(/parcel_probe_spec\.rb:29: Review ::ParcelProbe#note.*nil/, findings[4])
        assert_match(/parcel_probe_spec\.rb:38: Review ::ParcelProbe\.label.*nil/, findings[5])
        assert_match(/parcel_probe_spec\.rb:43: Review ::ParcelProbe\.label.*nil/, findings[6])
        assert_match(/parcel_probe_spec\.rb:72: Review ::ParcelProbe\.label.*nil/, findings[7])
        assert_match(/parcel_probe_spec\.rb:86: Review ::ParcelProbe\.label.*nil.*line 87,/, findings[8])
        assert_match(/parcel_probe_spec\.rb:90: Review ::ParcelProbe\.label.*nil.*line 92,/, findings[9])
        assert_match(/parcel_probe_spec\.rb:105: Review ::ParcelProbe\.label.*nil.*line 106,/, findings[10])
        assert_match(/parcel_probe_spec\.rb:117: Review ::ParcelProbe\.label.*Array.*String/, findings[11])
        assert_match(/parcel_probe_spec\.rb:121: Review ::ParcelProbe\.label.*Hash.*String/, findings[12])
        assert_match(/parcel_probe_spec\.rb:129: Review ::ParcelProbe\.label.*nil/, findings[13])
        assert_match(/parcel_probe_spec\.rb:133: Review ::ParcelProbe\.label.*nil/, findings[14])
        assert_match(/parcel_probe_spec\.rb:145: Review ::ParcelProbe\.label.*nil/, findings[15])
        assert_match(/parcel_probe_spec\.rb:149: Review ::ParcelProbe\.label.*nil/, findings.last)
        optional = check.call("String?")
        assert_equal 3, optional.size, optional.join
        assert_match(/parcel_probe_spec\.rb:8: Review ::ParcelProbe\.label.*bool.*String\?/, optional.first)
        assert_empty check.call("(String | bool | nil | Array[String] | Hash[Symbol, Integer])")
        assert_empty check.call("untyped")
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'spec'\nend\n")
        assert_equal findings, check.call("String")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "returns a literal from the replacement block" do
              allow(ParcelProbe).to receive(:label) { nil }
              ParcelProbe.label
            end
            it "returns a matching literal" do
              allow(ParcelProbe).to receive(:label) { "paid" }
              ParcelProbe.label
            end
            it "does not evaluate the replacement block" do
              allow(ParcelProbe).to receive(:label) { ParcelProbe.other }
              ParcelProbe.label
            end
            it "does not assume the block reaches its last expression" do
              allow(ParcelProbe).to receive(:label) { next "paid" if ParcelProbe.other; nil }
              ParcelProbe.label
            end
            it "accepts a multiline replacement block" do
              allow(ParcelProbe).to receive(:label) do
                nil
              end
              ParcelProbe.label
            end
            it "returns a matching string from a multiline block" do
              allow(ParcelProbe).to receive(:label) do
                "paid"
              end
              ParcelProbe.label
            end
          end
        RUBY
        blocks = check.call("String")
        assert_equal 2, blocks.size, blocks.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.label.*nil/, blocks.first)
        assert_match(/parcel_probe_spec\.rb:21: Review ::ParcelProbe\.label.*nil/, blocks.last)
        assert_empty check.call("String?")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "uses the replacement with matching keywords" do
              allow(ParcelProbe).to receive(:tag).with(key: "box").and_return(nil)
              ParcelProbe.tag(key: "box")
            end
            it "uses a different keyword value" do
              allow(ParcelProbe).to receive(:tag).with(key: "box").and_return(nil)
              ParcelProbe.tag(key: "letter")
            end
            it "may change the stub while computing a keyword" do
              allow(ParcelProbe).to receive(:tag).with(key: ParcelProbe.other).and_return(nil)
              ParcelProbe.tag(key: ParcelProbe.other)
            end
            it "passes a positional hash instead of keywords" do
              allow(ParcelProbe).to receive(:tag).with(key: "box").and_return(nil)
              ParcelProbe.tag({ key: "box" })
            end
            it "uses the same keywords in another order" do
              allow(ParcelProbe).to receive(:tag).with(key: "box", size: 2).and_return(nil)
              ParcelProbe.tag(size: 2, key: "box")
            end
            it "changes one value while changing the order" do
              allow(ParcelProbe).to receive(:tag).with(key: "box", size: 2).and_return(nil)
              ParcelProbe.tag(size: 3, key: "box")
            end
            it "uses equivalent literal values" do
              allow(ParcelProbe).to receive(:tag).with(key: 'box', size: 0x10).and_return(nil)
              ParcelProbe.tag(size: 16, key: "box")
            end
            it "keeps symbol and string values distinct" do
              allow(ParcelProbe).to receive(:tag).with(key: :box).and_return(nil)
              ParcelProbe.tag(key: "box")
            end
            it "counts before constraining the message" do
              expect(ParcelProbe).to receive(:tag).once.with(key: "box").and_return(nil)
              ParcelProbe.tag(key: "box")
            end
            it "counts after constraining the message" do
              expect(ParcelProbe).to receive(:tag).with(key: "box").once.and_return(nil)
              ParcelProbe.tag(key: "box")
            end
            it "does not match a different keyword" do
              expect(ParcelProbe).to receive(:tag).once.with(key: "box").and_return(nil)
              ParcelProbe.tag(key: "other")
            end
            it "allows the promised result" do
              expect(ParcelProbe).to receive(:tag).once.with(key: "box").and_return("paid")
              ParcelProbe.tag(key: "box")
            end
            it "selects the matching override" do
              allow(ParcelProbe).to receive(:tag).and_return("paid")
              allow(ParcelProbe).to receive(:tag).with(key: "box").and_return(nil)
              ParcelProbe.tag(key: "box")
            end
            it "keeps the default for other keys" do
              allow(ParcelProbe).to receive(:tag).and_return("paid")
              allow(ParcelProbe).to receive(:tag).with(key: "box").and_return(nil)
              ParcelProbe.tag(key: "other")
            end
            it "does not report the shadowed default" do
              allow(ParcelProbe).to receive(:tag).and_return(nil)
              allow(ParcelProbe).to receive(:tag).with(key: "box").and_return("paid")
              ParcelProbe.tag(key: "box")
            end
          end
        RUBY
        keywords = check.call("String")
        assert_equal 6, keywords.size, keywords.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.tag.*nil/, keywords.first)
        assert_match(/parcel_probe_spec\.rb:20: Review ::ParcelProbe\.tag.*nil/, keywords[1])
        assert_match(/parcel_probe_spec\.rb:28: Review ::ParcelProbe\.tag.*nil/, keywords[2])
        assert_match(/parcel_probe_spec\.rb:36: Review ::ParcelProbe\.tag.*nil/, keywords[3])
        assert_match(/parcel_probe_spec\.rb:40: Review ::ParcelProbe\.tag.*nil/, keywords[4])
        assert_match(/parcel_probe_spec\.rb:53: Review ::ParcelProbe\.tag.*nil/, keywords.last)
        assert_empty check.call("String?")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            it "names the replacement with a string" do
              allow(ParcelProbe).to receive("label").and_return(nil)
              ParcelProbe.label
            end
            it "replaces a different method" do
              allow(ParcelProbe).to receive("other").and_return(nil)
              ParcelProbe.label
            end
            it "returns a matching value" do
              allow(ParcelProbe).to receive("label").and_return("paid")
              ParcelProbe.label
            end
          end
        RUBY
        quoted = check.call("String")
        assert_equal 1, quoted.size, quoted.join
        assert_match(/parcel_probe_spec\.rb:4: Review ::ParcelProbe\.label.*nil/, quoted.first)
        assert_empty check.call("String?")
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = false\n")
        assert_empty check.call("String")
      end
    end
  end
end
