# frozen_string_literal: true

# A draft checks the body and its caller without changing the saved RBS.
require "test_helper"
require "stringio"
load File.expand_path("../bin/check-hand", __dir__)

class CheckHandTest < Minitest::Test
  def test_saved_signatures_exclude_existing_diagnostics_and_keep_new_ones
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/cart.rb", "class Cart\n  def existing = 1\n  def size = 2\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def existing: () -> String\n  def size: () -> Integer\nend\n")
        FileUtils.cp_r("sig", "before")
        out = StringIO.new
        assert_equal 0, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_empty out.string
        File.write("sig/hand/cart.rbs", "class Cart\n  def size: () -> String\nend\n")
        assert_equal 1, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_includes out.string, "app/cart.rb:3:"
        refute_includes out.string, "app/cart.rb:2:"
        File.write("sig/hand/cart.rbs", "class Cart\n  def size: () -> untyped\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_includes out.string, "Draft loses Cart#size (result)"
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
          CheckHand.run(dir, out, StringIO.new)
          out.string.lines.grep(/customer_spec\.rb/)
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/customer_spec\.rb:6:/, findings.first)
      end
    end
  end

  def test_a_created_model_helper_can_expose_a_draft_argument
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n")
        FileUtils.mkdir_p("sig/hand")
        File.write("app/models/customer.rb", "\nclass Customer\n  def badge(value) = value.to_s\nend\n", mode: "a")
        File.write("test/badge_base_test_case.rb", "class BadgeBaseTestCase < ActiveSupport::TestCase\nend\n")
        File.write("test/badge_test.rb", <<~RUBY)
          require "test_helper"
          require_relative "badge_base_test_case"
          class BadgeTest < ActionDispatch::IntegrationTest
            def buyer = Customer.create!(name: "Aki", email: "aki@example.com")
            test "labels" do
              buyer.badge("paid")
              buyer.badge(nil)
            end
          end
          class LookupTest < BadgeBaseTestCase
            def recipient = Customer.find_by!(name: "Aki")
            test "labels" do
              recipient.badge(nil)
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/customer.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/customer.rbs", "class Customer\n  def badge: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), errors.string
          out.string.lines.grep(/badge_test\.rb/)
        end
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 2, findings.size, findings.join
        assert_match(/badge_test\.rb:13:/, findings.last)
        assert_match(/badge_test\.rb:7:/, findings.first)
        File.write("test/shared.rb", "Customer.stubs(:create!)\nCustomer.stubs(:find_by!)\n")
        assert_empty check.call("String")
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
          CheckHand.run(dir, out, StringIO.new)
          out.string.lines.grep(/parcel_meter_test\.rb/)
        end
        generated = File.binread("sig/sigfactory/parcel_meter_test.rbs")
        assert_empty check.call("String?")
        findings = check.call("String")
        assert_equal 2, findings.size, findings.join
        assert_match(/parcel_meter_test\.rb:6:/, findings.first)
        assert_match(/parcel_meter_test\.rb:7:/, findings.last)
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app', 'test'\nend\n")
        assert_equal findings, check.call("String")
        assert_empty check.call("String?")
        FileUtils.cp_r("sig", "before")
        FileUtils.rm_f("before/sigfactory/parcel_meter.rbs")
        File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def label: (String) -> String\nend\n")
        comparison = lambda do
          out = StringIO.new
          CheckHand.run(dir, out, StringIO.new, saved: "before")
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

  def test_collection_helpers_keep_record_keys_and_tuple_length_in_a_draft
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[app/services sig/hand])
        File.write("app/services/parcel_input.rb", "class ParcelInput\n  module Admin; end\n  def self.accept(value) = value.to_s\nend\n")
        File.write("test/parcel_input_test.rb", <<~RUBY)
          require "test_helper"
          class ParcelInput::ParcelInputTest < ActionDispatch::IntegrationTest
            def settings = { label: { name: "paid" } }
            def names = ["paid", "sent"]
            test "settings" do
              ParcelInput.accept(settings)
              ParcelInput.accept(names)
            end
          end
        RUBY
        File.write("test/admin_input_test.rb", <<~RUBY)
          require "test_helper"
          class ParcelInput::Admin::ParcelInputTest < ActionDispatch::IntegrationTest
            test("admin") { assert true }
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_input.rbs"), err
        generated = File.binread("sig/sigfactory/parcel_input/parcel_input_test.rbs")
        check = lambda do |type|
          File.write("sig/hand/parcel_input.rbs", "class ParcelInput\n  def self.accept: (#{type}) -> String\nend\n")
          out = StringIO.new
          errors = StringIO.new
          refute_equal 2, CheckHand.run(dir, out, errors), errors.string
          out.string.lines.grep(/parcel_input_test\.rb/)
        end
        assert_empty check.call("{ label: { name: String } } | [String, String]")
        assert_empty check.call("Hash[Symbol, Hash[Symbol, String]] | Array[String]")
        findings = check.call("String")
        assert_equal 2, findings.size, findings.join
        assert_match(/parcel_input_test\.rb:6:/, findings.first)
        assert_match(/parcel_input_test\.rb:7:/, findings.last)
        assert_equal generated, File.binread("sig/sigfactory/parcel_input/parcel_input_test.rbs")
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
          CheckHand.run(dir, out, StringIO.new)
          out.string.lines.grep(/parcel_meter_test\.rb/)
        end
        assert_empty check.call("12")
        findings = check.call("String")
        assert_equal 1, findings.size, findings.join
        assert_match(/parcel_meter_test\.rb:5:/, findings.first)
      end
    end
  end

  def test_a_test_helper_can_expose_a_literal_string
    check_string_helper("ActiveSupport::TestCase")
  end

  def test_an_integration_helper_can_expose_a_literal_string
    check_string_helper("ActionDispatch::IntegrationTest")
  end

  def check_string_helper(parent)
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
          class ParcelMeterTest < #{parent}
            def state = 'paid!'
            test "labels" do
              ParcelMeter.label(state)
            end
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def self.label: (#{type}) -> String\nend\n")
          out = StringIO.new
          CheckHand.run(dir, out, StringIO.new)
          out.string.lines.grep(/parcel_meter_test\.rb/)
        end
        assert_empty check.call('"paid!"')
        assert_empty check.call("String")
        findings = check.call('"open"')
        assert_equal 1, findings.size, findings.join
        assert_match(/parcel_meter_test\.rb:5:/, findings.first)
      end
    end
  end

  def test_a_singleton_method_on_a_fresh_test_object_checks_its_draft_result
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[app/services app/jobs sig/hand])
        config = "config/application.rb"
        File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"active_job/railtie\""))
        File.write("app/jobs/parcel_job.rb", "class ParcelJob < ActiveJob::Base\n  def label = 'sent'\nend\n")
        File.write("app/services/parcel_meter.rb", "class ParcelMeter\n  def self.first = new\n  def label = 'paid'\nend\n")
        File.write("test/parcel_meter_test.rb", <<~RUBY)
          require "test_helper"
          class ParcelMeterTest < ActiveSupport::TestCase
            test "labels" do
              parcel = ParcelMeter.new
              def parcel.label = 12
              @parcel = ParcelMeter.new
              def @parcel.label = 12
            end
            def setup
              @from_setup = ParcelMeter.new
            end
            test "overrides the result" do
              def @from_setup.label = 12
            end
          end
          class BlockMeterTest < ActiveSupport::TestCase
            setup do
              @from_block = ParcelMeter.new
            end
            test "overrides the block result" do
              def @from_block.label = 12
            end
          end
          class ParcelJobTest < ActiveJob::TestCase
            def setup
              @other_meter = ParcelMeter.first
              @job_meter = ParcelJob.new
            end
            test "overrides the job result" do
              def @other_meter.label = "ok"
              def @job_meter.label = 12
              @job_meter.label
            end
            test "uses the original label" do
              @job_meter.label
            end
            test "uses a valid replacement" do
              def @other_meter.label = "valid"
              def @job_meter.label = "sent"
              @job_meter.label
            end

            private

            def example_label = "valid"
          end
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_meter.rbs"), err
        generated = File.binread("sig/sigfactory/parcel_meter_test.rbs")
        ["String | Integer", "String"].each do |type|
          File.write("sig/hand/parcel_job.rbs", "class ParcelJob\n  def label: () -> #{type}\nend\n")
          File.write("sig/hand/parcel_meter.rbs", "class ParcelMeter\n  def label: () -> #{type}\nend\n")
          out = StringIO.new
          CheckHand.run(dir, out, StringIO.new)
          findings = out.string.lines.grep(/test\/parcel_meter_test\.rb:/)
          if type == "String"
            assert_equal 5, findings.size, findings.join
            assert_match(/parcel_meter_test\.rb:5:/, findings.first)
            assert_match(/parcel_meter_test\.rb:7:/, findings[1])
            assert_match(/parcel_meter_test\.rb:13:/, findings[2])
            assert_match(/parcel_meter_test\.rb:21:/, findings[3])
            assert_match(/parcel_meter_test\.rb:31:/, findings.last)
          else
            assert_empty findings
          end
        end
        assert_equal generated, File.binread("sig/sigfactory/parcel_meter_test.rbs")
      end
    end
  end

  def test_only_a_generated_group_gets_a_note_in_the_draft
    Dir.mktmpdir do |root|
      path = "spec/parcel_spec.rb"
      text = "RSpec.describe Parcel do |group|\n  context 'nested' do\n  end\nend\n"
      assert_equal text, CheckHand.example_text(root, path, text)
      owner = Sigfactory::Specs.name(path, 1)
      file = File.join(root, "sig/sigfactory", Sigfactory::Signatures.path_of(owner))
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "class ::Other < ::Object\nend\n")
      assert_equal text, CheckHand.example_text(root, path, text)
      File.write(file, "class ::#{owner} < ::Object\nend\n")
      expected = text.sub("|group|", "|group| # @implements ::#{owner}")
      assert_equal expected, CheckHand.example_text(root, path, text)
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
          status = CheckHand.run(dir, out, StringIO.new)
          refute_equal 2, status, out.string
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

  def test_stub_examples_stay_inside_unconditional_groups_without_metadata
    tree = Prism.parse(<<~RUBY)
      RSpec.describe Parcel do
        context "a customer" do
          describe "an order" do
            it("uses a label") { label }
          end
        end
        context "skipped", skip: true do
          it("never runs") { label }
        end
        before do
          it("in a hook") { label }
        end
        if enabled?
          it("conditional") { label }
        end
      end
    RUBY
    assert tree.success?
    examples = CheckHand.stub_examples(tree.value.statements.body.first)
    assert_equal ['it("uses a label") { label }'], examples.map(&:slice)
  end

  def test_a_symbol_from_a_let_is_checked_against_the_draft_literal
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services app/views/parcels sig/hand])
        File.write("app/views/parcels/show.html.erb", "<p>Did you receive it?</p><%= 'yes' %>")
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(value) = value.to_s\nend\n")
        File.write("spec/rails_helper.rb", "require 'rspec/rails'\nrequire 'rspec/mocks'\n")
        File.write("spec/parcel_probe_spec.rb", <<~RUBY)
          require "rails_helper"
          RSpec.describe ParcelProbe do
            let(:status) { :paid }
            it("labels the payment") { ParcelProbe.label(status) }
            it "replaces an unrelated constructor" do
              allow(ParcelProbe).to receive(:new).and_return(nil)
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
          CheckHand.run(dir, out, StringIO.new)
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
          CheckHand.run(dir, out, StringIO.new)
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
        assert_equal 5, results.size, results.join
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
          CheckHand.run(dir, out, StringIO.new)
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
        assert_equal generated, File.binread("sig/sigfactory/parcel_probe.rbs")
      end
    end
  end

  def test_equivalent_literals_and_open_alternatives_allow_a_replacement
    [["0x10", "16"], ["'paid'", '"paid"'], [":paid", ":paid | :open"],
     ["false", "false?"], ["nil", "true?"], ["12", "untyped | 1"]].each do |source, draft|
      value = Prism.parse(source).value.statements.body.first
      refute CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(value), value), draft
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
          RSpec.describe ParcelProbe do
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
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        check = lambda do |types|
          methods = %w[state code ready label].zip(types).map { |name, type| "  def self.#{name}: () -> #{type}" }
          File.write("sig/hand/parcel_probe.rbs", (["class ParcelProbe"] + methods + ["end"]).join("\n") + "\n")
          out = StringIO.new
          CheckHand.run(dir, out, StringIO.new)
          out.string.lines.grep(/parcel_probe_spec\.rb/)
        end
        findings = check.call([":open", "1", "true", '"paid"'])
        assert_equal 4, findings.size, findings.join
        %w[state code ready label].each_with_index do |name, i|
          assert_match(/parcel_probe_spec\.rb:#{4 + 4 * i}: Review ::ParcelProbe\.#{name}\./, findings[i])
        end
        assert_empty check.call([":open | :paid", "1 | 2", "true | false", '"paid" | "open"'])
        assert_empty check.call(%w[Symbol Integer bool String])
      end
    end
  end

  def test_a_mocha_replacement_read_by_the_first_statement_of_an_app_method
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "delivery" do
          item = reader
          item.stubs(:label).returns(nil)
          error = assert_raises(ArgumentError) { item.deliver }
        end
      end
    RUBY
    site = lambda do |line, column, method, declaration|
      { "start" => { "line" => line, "column" => column }, "kind" => "typed",
        "method_name" => method, "method_decls" => [declaration] }
    end
    calls = [
      site.call(2, 2, "test", "::ActiveSupport::TestCase.test"),
      site.call(4, 4, "stubs", "::Mocha::ObjectMethods#stubs").merge("receiver_type" => "::Parcel"),
      site.call(5, 12, "assert_raises", "::ActiveSupport::Testing::Assertions#assert_raises"),
      site.call(5, 43, "deliver", "::Parcel#deliver")
    ]
    hand = { "sig/parcel.rbs" => "class Parcel\n  def label: () -> String\nend\n" }
    claims = { ["::Parcel#label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
    Dir.mktmpdir do |root|
      path = "app/parcel.rb"
      FileUtils.mkdir_p(File.join(root, "app"))
      row = Struct.new(:path, :line).new(path, 2)
      definitions = { ["::Parcel", "deliver"] => [row] }
      inner = site.call(3, 11, "label", "::Parcel#label")
      project = Struct.new(:root).new(root)
      project.define_singleton_method(:call_files) { |_| [{ "calls" => [inner] }] }
      review = lambda do |body, text = source|
        File.write(File.join(root, path), "class Parcel\n  def deliver\n    code = #{body}\n  end\nend\n")
        CheckHand.stub_reviews("test/parcel_test.rb", text, calls, claims) do |owner, method, name|
          CheckHand.first_stub_read?(project, definitions, owner, method, name)
        end
      end
      assert_equal 1, review.call("label").size
      assert_empty review.call("label if ready?")
      assert_empty review.call("other.label")
      assert_empty review.call("label", source.sub("item.deliver", "elsewhere.deliver"))
      assert_empty review.call("label", source.sub("assert_raises", "custom_assert"))
      inner["method_decls"] = ["::Other#label"]
      assert_empty review.call("label")
      inner["method_decls"] = ["::Parcel#label"]
      definitions.values.first << row
      assert_empty review.call("label")
    end
  end

  def test_a_mocha_stub_needs_both_declarations_and_an_immediate_read
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "missing label" do
          Parcel.stubs(:label).returns(nil)
          Parcel.label
        end
      end
    RUBY
    calls = [
      [2, 2, "test", "::ActiveSupport::TestCase.test"],
      [3, 4, "stubs", "::Mocha::ObjectMethods#stubs"],
      [4, 4, "label", "::Parcel.label"]
    ].map do |line, column, name, declaration|
      { "start" => { "line" => line, "column" => column }, "method_name" => name,
        "kind" => "typed", "method_decls" => [declaration] }
    end
    review = lambda do |text, rows, type = "String"|
      hand = { "sig/parcel.rbs" => "class Parcel\n  def self.label: () -> #{type}\nend\n" }
      claims = { ["::Parcel.label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
      CheckHand.stub_reviews("test/parcel_test.rb", text, rows, claims)
    end
    messages = review.call(source, calls)
    assert_equal 1, messages.size
    assert_includes messages.first, "test/parcel_test.rb:3: Review ::Parcel.label. The stub returns nil"
    assert_empty review.call(source, calls, "String?")
    assert_empty review.call(source.sub("nil", '"paid"'), calls)
    assert_empty review.call(source.sub(":label", ":code"), calls)
    assert_empty review.call(source.sub("Parcel.label", "Parcel.stubs(:label).returns('ok'); Parcel.label"), calls)
    assert_empty review.call(source, calls.take(2))
    assert_empty review.call(source, calls + [calls[1]])
    assert_empty review.call(source, calls.map { _1 == calls[1] ? _1.merge("method_decls" => ["::Parcel.stubs"]) : _1 })
  end

  def test_only_the_immediate_stub_of_a_draft_result_needs_review
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Dir.chdir(dir) do
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        FileUtils.mkdir_p(%w[spec app/services sig/hand])
        File.write("app/services/parcel_probe.rb", "class ParcelProbe\n  def self.label(key = 'x') = key\n  def self.render(value) = value.to_s\n  def self.other = 'open'\n  def note = 'sent'\nend\n")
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
        RUBY
        _, _, err = Shop.sigfactory(dir, "rbs")
        assert File.file?("sig/sigfactory/parcel_probe.rbs"), err
        check = lambda do |type|
          File.write("sig/hand/parcel_probe.rbs", "class ParcelProbe\n  def self.label: (?String) -> #{type}\n  def note: () -> #{type}\nend\n")
          out = StringIO.new
          CheckHand.run(dir, out, StringIO.new)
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
        assert_empty check.call("String | bool | nil | Array[String] | Hash[Symbol, Integer]")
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
        File.write("Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("config/sigfactory.rb", "Sigfactory.check_tests = false\n")
        assert_empty check.call("String")
      end
    end
  end

  def test_no_second_overload_review_without_a_pick
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "test"))
      File.write(File.join(root, "test/item.rb"), "items.first\n")
      project = Sigfactory::ScarpProject.allocate
      requests = []
      project.define_singleton_method(:returning_nil) { |_| }
      project.define_singleton_method(:checking_tests) { |_, apart:| }
      project.define_singleton_method(:added_tests) { ["test/item.rb"] }
      project.define_singleton_method(:diagnostics) { |_, every: false| requests << every; [] }
      project.define_singleton_method(:calls) { |_| [] }

      assert_empty CheckHand.test_callers(root, project, [["::Item", :instance, :label]], StringIO.new)
      assert_equal [true], requests
    end
  end

  def test_only_the_handwritten_owner_gets_an_assignment_hint_on_a_shared_line
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        generated = []
        hand = []
        source = []
        [false, true].product([false, true], ["", "'船'; "]).each_with_index do |(wrong, reverse, prefix), i|
          generated << "class Bag#{i}\n  @size: Integer\nend"
          hand << "class Cart#{i}\n  @size: Integer\nend"
          cart = "class Cart#{i}; def initialize = @size = #{wrong ? 'false' : '1'}; end"
          bag = "class Bag#{i}; def initialize = @size = 'tea'; end"
          source << prefix + (reverse ? [bag, cart] : [cart, bag]).join("; ")
        end
        File.write("sig/sigfactory/bag.rbs", generated.join("\n"))
        File.write("sig/hand/cart.rbs", hand.join("\n"))
        File.write("app/cart.rb", source.join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal %w[5 6 7 8], out.string.scan(/app\/cart.rb:(\d+):\d+:/).flatten, out.string
      end
    end
  end

  def test_assignment_hints_include_compound_and_multiple_writes
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        forms = ["@size = false", "@size ||= false", "@size = 1; @size &&= false",
                 "@size, _ = false, 1", "_, @size = 1, false", "(_, @size), _ = [1, false], 1", "@size = 1; @size += 0.5"]
        generated = []
        hand = []
        source = []
        forms.product([:wrong, :correct, :generated]).each_with_index do |(body, kind), i|
          owner = "Cart#{i}"
          body = body.sub("false", "2").sub("0.5", "1") if kind == :correct
          generated << "class #{owner}\n  def initialize: () -> void\nend"
          (kind == :generated ? generated : hand) << "class #{owner}\n  @size: Integer\nend"
          source << "class #{owner}; def initialize; #{body}; end; end"
        end
        File.write("sig/sigfactory/cart.rbs", generated.join("\n"))
        File.write("sig/hand/cart.rbs", hand.join("\n"))
        File.write("app/cart.rb", source.join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal [1, 4, 7, 10, 13, 16, 19], out.string.scan(/app\/cart.rb:(\d+):\d+: .*Cannot assign/).flatten.map(&:to_i), out.string
      end
    end
  end

  def test_incompatible_assignment_hints_at_handwritten_stores
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        generated = ["class Plain", "end", "class Linked", "end"]
        hand = []
        source = []
        rejected = []
        5.times do |i|
          ["Plain?", "(Plain | Linked)?", "Object?", nil].each_with_index do |type, j|
            owner = "Board#{i}Case#{j}"
            generated.concat(["class #{owner}", "  @rows: Plain?", "end"]) unless type
            hand << "class #{owner}"
            hand << "  @rows: #{type}" if type
            hand.concat(["  def rows: () -> (Plain | Linked)", "  def display: () -> void", "end"])
            source.concat(["class #{owner}", "  def rows = Linked.new", "  def display"])
            rejected << source.size + 1 if j.zero?
            source.concat(["    @rows = #{'(' * i}rows#{')' * i}", "    nil", "  end", "end"])
          end
        end
        File.write("sig/sigfactory/board.rbs", generated.join("\n"))
        File.write("sig/hand/board.rbs", hand.join("\n"))
        File.write("app/board.rb", source.join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal rejected, out.string.scan(/app\/board.rb:(\d+):\d+:/).flatten.map(&:to_i), out.string
      end
    end
  end

  def test_reflective_test_writes_only_ask_about_matching_handwritten_stores
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def initialize: () -> void\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @size: Integer\nend\n")
        File.write("app/cart.rb", "class Cart\n  def initialize = @size = 1\nend\n")
        File.write("test/cart_test.rb", <<~RUBY)
          raise "Do not run tests"
          cart.instance_variable_set(:@other, false)
          # cart.instance_variable_set(:@size, false)
          cart.instance_variable_get(:@size)
          cart.instance_variable_set(variable, false)
        RUBY
        before = StringIO.new
        assert_equal 0, CheckHand.run(root, before, StringIO.new), before.string
        File.open("test/cart_test.rb", "a") do |file|
          file.puts 'cart.instance_variable_set(:@size, false)'
          file.puts 'cart.instance_variable_set("@size", value)'
          file.puts 'cart.instance_variable_set(("@size"), false)'
          file.puts 'cart.instance_variable_set(((:@size)), false)'
          file.puts 'cart.instance_variable_set((variable), false)'
          file.puts 'cart.instance_variable_set((:@size; :@other), false)'
          file.puts 'cart.instance_variable_set("@si" "ze", false)'
          file.puts 'cart.instance_variable_set(("@s" "i" "ze"), false)'
          file.puts 'cart.instance_variable_set("@si" "#{suffix}ze", false)'
          file.puts 'cart.instance_variable_set("@si" "zes", false)'
        end
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews, rest = out.string.lines.partition { _1.include?("Review instance_variable_set") }
        assert_equal before.string, rest.join
        assert_equal %w[6 7 8 9 12 13], reviews.map { _1.split(":")[1] }
        assert_includes reviews.first, "sig/hand/cart.rbs:2"
      end
    end
  end

  def test_indirect_test_writes_review_only_the_written_variable
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def initialize: () -> void\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @size: Integer\nend\n")
        File.write("app/cart.rb", "class Cart\n  def initialize = @size = 1\nend\n")
        calls = %w[send __send__ public_send].map { |name| "cart.#{name}(OP, KEY, false)" }
        %w[method public_method].product(["call(KEY, false)", "[KEY, false]", "(KEY, false)", "to_proc.call(KEY, false)", "to_proc.yield(KEY, false)", "to_proc().yield(KEY, false)", "to_proc.===(KEY, false)", "to_proc[KEY, false]", "dup.to_proc.clone.yield(KEY, false)"]).each do |lookup, call|
          calls << "cart.#{lookup}(OP)#{'.' unless call.start_with?('[')}#{call}"
        end
        calls.concat(["Kernel.instance_method(OP).bind_call(cart, KEY, false)",
                      "Kernel.instance_method(OP).bind(cart).call(KEY, false)",
                      "cart.send(*[OP, KEY, false])", "cart.public_send(OP, *[KEY, false])"])
        calls.concat(["cart.send(:send, OP, KEY, false)", "cart.method(:send).call(OP, KEY, false)",
                      "cart.public_method(OP).curry.call(KEY, false)", "cart.method(OP).to_proc.dup.call(KEY, false)",
                      "Kernel.instance_method(OP).bind(cart).to_proc.yield(KEY, false)",
                      "cart.method(OP).public_send(:call, KEY, false)", "cart.public_send(:method, OP).call(KEY, false)",
                      "cart.__send__(:public_send, :send, OP, KEY, false)", "cart.method(:public_send).call(:send, OP, KEY, false)"])
        calls.concat(["cart.method(OP).curry.call.call(KEY, false)", "cart.method(OP).curry.call(KEY).call(false)",
                      "cart.method(OP).curry[].yield(KEY)[false]", "cart.method(OP).curry.call.call.call(KEY, false)",
                      "(cart.method(OP) >> :itself.to_proc).call(KEY, false)",
                      "(:itself.to_proc << cart.method(OP)).call(KEY, false)",
                      "(cart.method(OP).to_proc >> :itself.to_proc).yield(KEY, false)",
                      "(cart.method(OP).curry >> :itself.to_proc).call(KEY).call(false)"])
        %w[method public_method].product(["call(KEY, *values)", "call(KEY).call(*values)",
                                         "call.call(KEY, *values)", "yield(KEY)[*values]"]).each do |lookup, form|
          calls << "cart.#{lookup}(OP).curry.#{form}"
        end
        writes = calls.product([":instance_variable_set", '("instance_" "variable_set")'], [":@size", '("@si" "ze")']).map do |call, op, key|
          call.sub("OP", op).sub("KEY", key)
        end
        controls = writes.flat_map do |line|
          [line.gsub("size", "other").gsub('"ze"', '"de"'), line.sub("variable_set", "variable_get").sub(", false", "").sub(".call(false)", "").sub("[false]", "").sub(", *values", "").sub(".call(*values)", "").sub("[*values]", "")]
        end
        writes << "cart.instance_variable_set(:@size, *values)"
        controls << "cart.method(:instance_variable_set).curry.call(:@size)" << "cart.method(:instance_variable_set).curry.call.call(:@size)"
        controls << "cart.method(:instance_variable_set).yield(:@size, false)"
        controls << "cart.method(:instance_variable_set).curry.call(*values, :@size, false)"
        controls << "cart.send(*args, :@size, false)" << "cart.method(name).call(:@size, false)"
        File.write("test/cart_test.rb", (writes + controls).join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews = out.string.lines.grep(/Review instance_variable_set/)
        assert_equal (1..writes.size).to_a, reviews.map { _1.split(":")[1].to_i }.sort
      end
    end
  end

  def test_extra_test_callers_only_add_sample_reviews
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/draw.rbs", "class Draw\nend\n")
        File.write("sig/hand/draw.rbs", "class Draw\n  def take: (Integer n) -> bool\nend\n")
        File.write("app/draw.rb", "class Draw\n  def take(n) = true\nend\nDraw.new.take(1)\n")
        original = StringIO.new
        assert_equal 0, CheckHand.run(root, original, StringIO.new), original.string
        File.write("test/draw_test.rb", <<~RUBY)
          Draw.new.take("wrong")
          Draw.new.take([1].take(0).sample)
          raise "Do not run this file"
        RUBY
        out = StringIO.new
        err = StringIO.new
        assert_equal 3, CheckHand.run(root, out, err), out.string
        reviews, other = out.string.lines.partition { _1.include?("Review Array#sample") }
        assert_equal 1, reviews.size
        assert_includes reviews.first, "test/draw_test.rb:2:"
        assert_equal original.string, other.join
        assert_includes err.string, "1 Ruby files, 0 diagnostics"

        File.write("test/draw_test.rb", "Draw.new.take([1][2])\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review Array#[]"

        File.write("test/draw_test.rb", "Draw.new.take({a: 1}[:b])\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review Hash#[]"

        # A typed call found only in a test cannot discharge a promise.
        File.write("app/draw.rb", "class Draw\n  def take(n) = true\nend\n")
        File.write("test/draw_test.rb", "Draw.new.take([1].sample)\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "the checker followed no value"
        refute_includes out.string, "Review Array#sample"
      end
    end
  end

  def test_a_scalar_id_can_reveal_a_nil_read_hidden_by_an_array_overload
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", <<~RBS)
          class Box
          end
          class User
            def self.find: (Integer | String) -> User
                         | (Array[Integer]) -> Array[User]
            def count: () -> Integer?
            def count=: (Integer) -> Integer
          end
        RBS
        ids = ["Integer", "String", "Integer | String"]
        reads = ["user.count + 1", "user.count += 1", "user.count.to_i + 1", "(user.count || 0) + 1"]
        cases = ids.product(reads, %w[id user_id])
        body = cases.map.with_index do |(_, read, key), i|
          "  def item#{i}(#{key}:); user = User.find(#{key}); #{read}; end"
        end
        draft = cases.map.with_index do |(id, _, key), i|
          "  def item#{i}: (#{key}: (#{id} | Array[Integer])) -> void"
        end
        text = ["class Box", *draft, "end"].join("\n")
        File.write("sig/hand/box.rbs", text)
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map { |i| i + 2 if reads.take(2).include?(cases[i][1]) }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review find/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("sig/hand/box.rbs")
      end
    end
  end

  def test_only_matching_members_are_removed
    generated = <<~RBS
      # café
      module Store
        class Item
          @amount: untyped
          def amount: () -> untyped
                    | (Integer) -> untyped
          def self.amount: () -> String
        end
      end
      class Other
        def amount: () -> Integer
      end
    RBS
    names = Set[["::Store::Item", :instance, :amount], ["::Store::Item", :ivar, :@amount]]
    copy = CheckHand.overlay("item.rbs", generated, names)
    assert_equal generated.lines.size, copy.lines.size
    refute_includes copy, "untyped"
    assert_includes copy, "def self.amount: () -> String"
    assert_includes copy, "def amount: () -> Integer"
    RBS::Parser.parse_signature(copy)
  end

  def test_shared_draft_replaces_both_generated_methods
    names = CheckHand.draft_names("hand.rbs" => "class A\n  def self?.f: () -> untyped\nend\n")
    generated = "class A\n  def f: () -> Integer\n  def self.f: () -> Integer\n  def keep: () -> String\nend\n"
    copy = CheckHand.overlay("a.rbs", generated, names)
    refute_includes copy, "Integer"
    assert_includes copy, "def keep"
  end

  def test_attribute_and_alias_keys_are_selective
    hand = <<~RBS
      module Shop
        class Item
          attr_reader price(@amount): Integer
          attr_writer note(): String
          attr_accessor self.code: String
          alias cost price
        end
      end
    RBS
    owner = "::Shop::Item"
    assert_equal Set[[owner, :instance, :price], [owner, :ivar, :@amount],
                     [owner, :instance, :note=], [owner, :instance, :cost],
                     [owner, :singleton, :code], [owner, :singleton, :code=]],
                 CheckHand.draft_names("item.rbs" => hand)
    assert_equal hand, CheckHand.overlay("generated.rbs", hand, Set[[owner, :instance, :price]])
  end

  def test_draft_accessor_exposes_a_bad_assignment
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("lib/item.rb", "class Item\n  attr_accessor :label\nend\n")
        File.write("lib/use.rb", "Item.new.label = 1\n")
        path = "sig/sigfactory/item.rbs"
        saved = "class Item\n  @label: untyped\n  def label: () -> untyped\n  def label=: (untyped) -> untyped\nend\n"
        File.write(path, saved)
        File.write("sig/hand/item.rbs", "class Item\n  attr_accessor label: String\nend\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "lib/use.rb:"
        assert_includes out.string, "Integer"
        assert_includes out.string, "String"
        refute_match(/duplicat/i, out.string)
        assert_equal saved, File.read(path)
      end
    end
  end

  def test_body_only_overloads_depend_on_a_generated_alias
    Dir.mktmpdir do |root|
      dir = File.join(root, "sig/sigfactory")
      FileUtils.mkdir_p(dir)
      file = File.join(dir, "_needs.rbs")
      File.write(file, "module Sigfactory\n  type for_the_body_alone = bot\nend\n")
      hand = { "sig/draft.rbs" => <<~RBS }
        module Store
          class Item
            # ::Sigfactory::for_the_body_alone
            def save: (Integer price) -> String
                    | (untyped price) { (?) -> ::Sigfactory::for_the_body_alone } -> String
            def label: () { () -> String } -> String
            def other: () { () -> ::Other::for_the_body_alone } -> String
            def another: () { () -> Sigfactory::for_the_body_alone } -> String
          end
        end
      RBS
      rows = CheckHand.body_dependencies(root, hand)
      assert_equal 2, rows.size
      assert_match(/sig\/draft.rbs:5: save depends/, rows.first)
      assert_match(/sig\/draft.rbs:8: another depends/, rows.last)
      File.write(file, "module Sigfactory\nend\n")
      assert_empty CheckHand.body_dependencies(root, hand)
    end
  end

  def test_files_the_switches_add_can_contradict_a_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app db script/nested test config sig/sigfactory .sigfactory])
        File.write("Steepfile", "target :app do\n  check \"app\"\n  signature \"sig\"\nend\n")
        File.write("app/item.rb", "class Item\n  def label(name) = name\nend\n")
        File.write("app/use.rb", "Item.new.label(\"pen\")\n")
        File.write("db/seeds.rb", "Item.new.label(3)\n")
        File.write("script/example.rb", "Item.new.label(1)\n")
        File.write("script/nested/deeper.rb", "Item.new.label(2)\n")
        File.write("test/item_test.rb", "Item.new.label(:pen)\n")
        File.write("sig/sigfactory/item.rbs", "class Item\nend\n")
        File.write("sig/item.rbs", "class Item\n  def label: (String) -> String\nend\n")
        File.write(".sigfactory/facts.json", JSON.generate(check_db: true, check_scripts: true))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "db/seeds.rb:"
        assert_includes out.string, "script/example.rb:"
        assert_includes out.string, "script/nested/deeper.rb:"
        refute_includes out.string, "test/item_test.rb:"

        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "test/item_test.rb:"
      end
    end
  end

  def test_standard_library_from_saved_facts
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory .sigfactory])
        File.write("Steepfile", "target :app do\n  check \"lib\"\n  signature \"sig\"\nend\n")
        File.write("lib/item.rb", "class Item\n  def label = 1\nend\n")
        File.write("sig/sigfactory/item.rbs", "class Item\n  include MonitorMixin\nend\n")
        File.write("sig/item.rbs", "class Item\n  def label: () -> String\nend\n")
        File.write(".sigfactory/facts.json", JSON.generate(libraries: { loaded: ["monitor"] }))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "lib/item.rb:"
        refute_includes out.string, "MonitorMixin"
        refute_includes out.string, "none of it is checked"
      end
    end
  end

  def test_only_a_surviving_generic_writer_of_the_same_owner_and_kind_questions_a_reader
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[sig/sigfactory sig/hand])
        types = ["String", "Integer", "bool?", "String | Symbol"]
        cases = types.product(["generic", "bounded", "other", "class", "replaced", "typed"])
        draft = []
        generated = []
        cases.each_with_index do |(type, kind), i|
          draft << "class Box#{i}\n  def value: () -> (#{type})"
          draft << "  def value=: (#{type}) -> (#{type})" if kind == "replaced"
          draft << "end"
          signature = case kind
                      when "bounded" then "[V < String] (V) -> V"
                      when "typed" then "(Integer) -> Integer"
                      else "[Value] (Value) -> Value"
                      end
          owner = kind == "other" ? "Other" : "Box"
          generated << "class #{owner}#{i}\n  def #{'self.' if kind == 'class'}value=: #{signature}\nend"
        end
        hand = { "sig/hand/box.rbs" => draft.join("\n") }
        File.write("sig/sigfactory/box.rbs", generated.join("\n"))
        Dir.mktmpdir do |dir|
          writers = {}
          CheckHand.mirror(root, dir, hand, writers:)
          reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand))
          assert_equal %w[0 6 12 18], reviews.map { _1[/Box(\d+)#value/, 1] }, reviews.join("\n")
        end
      end
    end
  end

  def test_a_writer_and_a_store_can_meet_on_a_descendant
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/cart.rb", <<~RUBY)
          class BaseCart
            attr_writer :count
            def initialize = @count = 1
          end
          class Cart < BaseCart
            def initialize = @count = 1
          end
        RUBY
        File.write("sig/sigfactory/cart.rbs", "class BaseCart\n  def count=: [V] (V) -> V\nend\nclass Cart < BaseCart\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @count: Integer\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review @count of Cart: can count= store a value outside Integer?"
      end
    end
  end

  def test_writers_reach_descendants_and_mixin_hosts_but_not_siblings
    Dir.mktmpdir do |root|
      %w[include prepend].product(["Store", "Bridge"]).each do |mix, via|
        File.write(File.join(root, "models.rb"), <<~RUBY)
          module Shop
            module Store; end
            module Bridge; #{mix} Store; end
            class Parent; end
            class Cart < Parent; #{mix} #{via}; end
            class Child < Cart; end
            class Sibling < Parent; end
          end
          module Store; end
        RUBY
        receivers = CheckHand.writer_receivers(root, ["models.rb"])
        %w[Shop::Store Shop::Parent Shop::Cart Shop::Child Shop::Sibling Store].product(["Shop::Cart", "Shop::Child"]).each do |writer, store|
          writers = { ["::#{writer}", :instance, :count=] => "generated" }
          hand = { "cart.rbs" => "class #{store}\n  @count: Integer\n  @other: Integer\nend\n" }
          reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand), receivers)
          assert_equal %w[Shop::Sibling Store].include?(writer) ? 0 : 1, reviews.size, [mix, via, writer, store].inspect
        end
      end
    end
  end

  def test_a_writer_extended_onto_the_class_writes_its_class_instance_variable
    Dir.mktmpdir do |root|
      forms = ["class << Cart; include Store; end", "class << Cart; prepend Store; end",
               "Cart.extend Store", "Cart.singleton_class.include Store",
               "class Cart; class << self; include Store; end; end", "class Cart; extend Store; end",
               "class Cart; self.singleton_class.include Store; end", "class Cart; (self.singleton_class).include Store; end",
               "class Cart; (self).singleton_class.prepend(Store); end", "class Cart; singleton_class.include Store; end",
               "class Cart; self.singleton_class.send(:include, Store); end", "(Cart).extend Store", "Cart.send(:extend, Store)"]
      hand = { "hand.rbs" => "class Cart\n  self.@count: Integer\n  @count: Integer\nend\n" }
      writers = { ["::Store", :instance, :count=] => "generated" }
      forms.each do |form|
        File.write(File.join(root, "app.rb"), "module Store; end; class Cart; end; #{form}")
        receivers = CheckHand.writer_receivers(root, ["app.rb"])
        reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand), receivers)
        assert_equal 1, reviews.size, form
        assert_includes reviews.first, "Cart itself"
      end
      links = []
      CheckHand.overlay("sig/sigfactory/cart.rbs", "class Cart\n  extend Store\nend\n", Set.new, links:)
      receivers = CheckHand.writer_receivers(root, [], links)
      assert_equal 1, CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand), receivers).size
    end
  end

  def test_generic_store_reviews_match_the_owner_variable_and_method_kind
    types = ["String", "Integer?", "bool", "Array[String]"]
    cases = types.product(["@value", "self.@value", "@other", "@@value"], [true, false])
    hand = {}
    writers = {}
    expected = []
    cases.each_with_index do |(type, key, singleton), i|
      owner = "Item#{i}"
      path = "sig/hand/item#{i}.rbs"
      hand[path] = "class #{owner}\n  #{key}: #{type}\nend\n"
      writers[["::#{owner}", singleton ? :singleton : :instance, :value=]] = "generated"
      expected << path if key == (singleton ? "self.@value" : "@value")
    end
    reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand))
    assert_equal expected.sort, reviews.map { _1.split(":").first }.sort
  end

  def test_generic_writers_can_bypass_a_handwritten_store_type
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/cart.rb", "class Cart\n  attr_writer :count\n  def initialize = @count = 1\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def count=: [Value] (Value) -> Value\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @count: Integer\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review @count of Cart: can count= store a value outside Integer?"
      end
    end
  end

  def test_a_safe_call_on_a_literal_cannot_add_nil_to_a_boolean_result
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\n  def maybe: () -> Integer?\nend\n")
        valid = ["1&.even?", "(2)&.odd?", "'a'&.empty?", "false&.nil?", ":a&.nil?", "true&.nil?",
                 "[1]&.empty?", "{a: 1}&.empty?", "1.2&.zero?", "0&.even?"]
        invalid = ["1&.to_s", "maybe&.even?", "maybe&.odd?", "maybe&.zero?", "maybe&.positive?",
                   "'a'&.length", "1&.to_f", "1&.wrong", "[1]&.length", "{a: 1}&.size"]
        cases = valid + invalid
        body = cases.map.with_index { |call, i| "  def check#{i} = #{call}" }
        draft = cases.each_index.map { |i| "  def check#{i}: () -> bool" }
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal (12..21).to_a, out.string.scan(/lib\/box.rb:(\d+):\d+:/).flatten.map(&:to_i).uniq.sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_a_safe_call_returned_through_locals_can_still_be_nil
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def items: () -> untyped\nend\n")
        calls = ["items&.include?(1)", "items&.empty?", "items&.any?", "items&.nil?"]
        exposed = ["y = x", "(y = x)", "x", "return x", "(x)", "y = x; y", "y = (x); return (y)"]
        protected = ["!!x", "x || false", "x = false; x", "x ||= false; x", "return false unless x; x", "!x.nil?", "x ? true : false"]
        cases = calls.product(exposed + protected)
        body = cases.map.with_index { |(call, last), i| "  def check#{i}; x = #{call}; #{last}; end" }
        draft = cases.each_index.map { |i| "  def check#{i}: () -> bool" }
        File.write("lib/cart.rb", ["class Cart", *body, "end"].join("\n"))
        File.write("sig/hand/cart.rbs", ["class Cart", *draft, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map { |i| i + 2 if exposed.include?(cases[i].last) }
        assert_equal expected, out.string.lines.grep(/Review &\./).map { _1.split(":")[1].to_i }.sort
      end
    end
  end

  def test_an_untyped_safe_call_can_return_nil_instead_of_bool
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def items: () -> untyped\nend\n")
        File.write("lib/cart.rb", <<~RUBY)
          class Cart
            def has = items&.include?(1)
            def explicit
              return (items&.include?(1))
            end
            def coerced = !!items&.include?(1)
            def fallback = items&.include?(1) || false
            def optional = items&.include?(1)
            def self.has = true
          end
        RUBY
        File.write("sig/hand/cart.rbs", <<~RBS)
          class Cart
            def has: () -> bool
            def explicit: () -> bool
            def coerced: () -> bool
            def fallback: () -> bool
            def optional: () -> bool?
            def self.has: () -> bool
          end
        RBS
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews = out.string.lines.grep(/Review &\./)
        assert_equal %w[2 4], reviews.map { _1.split(":")[1] }
        assert_includes reviews.first, "nil receiver returns nil"
      end
    end
  end

  def test_one_location_for_two_methods
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("lib/item.rb", "class Item\n  def label = 'ok'\nend\n")
        File.write("sig/sigfactory/item.rbs", "class Item\nend\n")
        File.write("sig/hand/item.rbs", "class Item\n  def self?.label: () -> String\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "no evidence collected for the result of Item.label"
        refute_includes out.string, "Item#label"
      end
    end
  end

  def test_sample_passed_to_a_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        File.write("sig/hand/picker.rbs", "class Picker\n  def take: (Integer n) -> bool\n  def maybe: (Integer? n) -> void\n  def by: (num: Integer) -> void\nend\n")
        File.write("lib/picker.rb", <<~RUBY)
          class Picker
            def take(n) = true
            def maybe(n) = nil
            def by(num:) = nil
          end
          picker = Picker.new
          choices = (1..3).to_a - (1..5).to_a
          n = choices.sample
          picker.take([1, 2].sample)
          picker.maybe(n)
          picker.take(n) if n
          puts picker.take(n)
          picker.take(choices.sample)
          picker.by(num: choices.sample)
        RUBY
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal [12, 13, 14], out.string.scan(/picker\.rb:(\d+):\d+: Review Array#sample/).flatten.map(&:to_i).sort, out.string
        refute_includes out.string, "[error]"
      end
    end
  end

  def test_parentheses_around_a_choice_do_not_hide_a_nil_argument
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/item.rbs", "class Item\nend\n")
        File.write("sig/hand/item.rbs", "class Item\n  def use: (k: Integer) -> String\nend\n")
        calls = %w[first last sample min max].flat_map do |method|
          ["item.use(k: (([2].take(0)).#{method}))", "v = (([2].drop(1).#{method})); item.use(k: (v))",
           "item.use(k: (([2].#{method})))", "item.use(k: ([2].take(0).#{method} || 1))"]
        end
        File.write("lib/item.rb", ["class Item", "  def use(k:) = k.even?.to_s", "end", "item = Item.new", *calls].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = calls.each_index.select { _1 % 4 < 2 }.map { _1 + 5 }
        assert_equal expected, out.string.scan(/item\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_array_choices_at_a_draft_return
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        methods = %w[first last sample min max].product(["[1] - [1]", "[1]", "[1].select { false }", "[1].drop(1)"])
        draft = methods.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = methods.map.with_index { |(pick, list), i| "  def item#{i} = (#{list}).#{pick}" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = methods.each_index.reject { |i| methods[i].last == "[1]" }.map { |i| i + 2 }
        assert_equal expected, out.string.scan(/picker\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
        refute_includes out.string, "[error]"
      end
    end
  end

  def test_a_missing_entry_can_short_circuit_a_handwritten_return
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = [["Hash[Symbol, String]", "x[:title]"], ["Array[String]", "x[0]"]].flat_map do |type, read|
          expressions = ["#{read} && (#{read} = 'a')", "#{read} && 'a'", "#{read} &&= 'a'",
                         "#{read} ||= 'a'", "#{read} || 'a'", "(#{read} && 'a') || 'b'"]
          expressions.product(["String", "String?"]).map { |expr, result| [type, expr, result] }
        end
        draft = cases.map.with_index { |(type, _, result), i| "  def item#{i}: (#{type}) -> #{result}" }
        body = cases.map.with_index { |(_, expr, _), i| "  def item#{i}(x); #{expr}; end" }
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal [2, 4, 6], out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal [14, 16, 18], out.string.scan(/box\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_fallback_lists_can_both_be_empty
    missing = ["x.first || y.first", "x.first || y.last", "x.first || y[0]", "x.first || (y.first || x.last)",
               "v = x.first; v ||= y.first", "v = x.first; v ||= y.first; v",
               "x.empty? ? y.first : x.first", "if x.empty?; 'ok'; else; x.clear; x.last; end",
               "x.empty? ? 'ok' : y.first", "x.empty? ? 'ok' : x[2]"]
    safe = ["x.first || 'ok'", "x.first || 'ok' || y.last", "x.first || ['ok'].first",
            "v = x.first; v ||= 'ok'", "v = x.first; v ||= 'ok'; v",
            "x.first || y.first || 'ok'", "x.empty? ? 'ok' : x.first", "x.first || (y.first || 'ok')",
            "x.first || (y.empty? ? 'ok' : y.first)", "unless x.empty?; x.last; else; 'ok'; end"]
    assert_list_reviews(missing, safe)
  end

  def test_only_an_immediate_read_of_the_nonempty_list_is_protected
    guard = "return 'ok' if x.empty?; "
    missing = ["y.first", "x.clear; x.first", "x[2]", "x[-2]", "x.shift; x.last"].map { guard + _1 }
    missing += ["return x.first if x.empty?; 'ok'", "return 'ok' unless x.empty?; x.first",
               "return 'ok' if y.empty?; x.first", "if x.empty?; return 'ok'; else; x.clear; end; x.last"]
    safe = %w[first last sample shift min max at(0) slice(-1) delete_at(0) slice!(-1)].map { guard + "x.#{_1}" }
    safe += [guard + "x[0]", guard + "x[-1]", guard + "return x.first",
             "return x.first unless x.empty?; 'ok'", "x.empty? ? 'ok' : x[0]", "x.empty? ? 'ok' : x.sample"]
    assert_list_reviews(missing, safe)
  end

  def test_a_local_can_carry_a_pick_out_of_a_branch
    missing = [
      "v = 'ok'; v = x.first if y.empty?; v",
      "v = 'ok'; v = x.first unless y.empty?; v",
      "v = 'ok'; if y.empty?; v = x.first; else; v = y.last; end; v",
      "v = x.first; v = 'ok' if y.empty?; v",
      "v = 'ok'; v = x.first if x.empty?; v",
      "v = y.empty? ? x.first : 'ok'; v",
      "v = 'ok'; v = x.first if y.empty?; return v",
      "v = 'ok'; if y.empty?; return v; elsif x.empty?; v = x.last; end; v",
      "v = 'ok'; unless x.empty?; x.clear; v = x.first; end; v",
      "v = 'ok'; if y.empty?; v = x.first; end; w = v; w"
    ]
    safe = [
      "v = x.first; v = 'ok' if v.nil?; v",
      "v = 'ok'; v = x.first unless x.empty?; v",
      "v = 'ok'; if x.empty?; v = 'ok'; else; v = x.first; end; v",
      "v = 'ok'; v = x.first if y.empty?; v = 'ok'; v",
      "v = 'ok'; v = x.first if y.empty?; v || 'ok'",
      "v = x.empty? ? 'ok' : x.first; v",
      "v = 'ok'; if y.empty?; v = x.first; return 'ok'; end; v",
      "v = 'ok'; if y.empty?; v = x.first; v = 'ok'; end; v",
      "v = 'ok'; v = x.first if y.empty?; return 'ok' unless v; v",
      "v = x.first; if y.empty?; v = 'ok'; else; v = 'other'; end; v"
    ]
    assert_list_reviews(missing, safe)
  end

  def assert_list_reviews(missing, safe)
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = (missing + safe).product(["String", "String?"])
        draft = cases.map.with_index { |(_, result), i| "  def item#{i}: (Array[String], Array[String]) -> #{result}" }
        body = cases.map.with_index { |(expr, _), i| "  def item#{i}(x, y); #{expr}; end" }
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = missing.each_index.map { |i| 2 + 2 * i }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_hash_alias_can_remove_a_key_before_a_draft_read
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        edits = ["other.clear", "other.delete(:a)", "other.shift", "other.replace({b: 2})"]
        controls = ["other.delete(:b)", "other.replace({a: 4})", "other.clear; other[:a] = 3",
                    "other = {b: 2}; other.clear", "other.delete(:z)", "other.clear; h = {a: 3}"]
        cases = (edits + controls).product(["h", "h.dup", "h.clone", "(h)"], ["h[:a]", "return h[:a]", "h[:a] || 0", "v = h[:a]; v", "other[:a]"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        expected = []
        body = cases.map.with_index do |(edit, source, read), i|
          missing = edits.include?(edit) && !source.include?(".") && !read.include?("||")
          missing = edits.include?(edit) || edit.include?("other = ") || edit.include?("h = ") if read == "other[:a]"
          expected << i + 2 if missing
          "  def item#{i}; h = {a: 1, b: 2}; other = #{source}; #{edit}; #{read}; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_hash_aliases_with_boolean_values_and_literal_keys
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        entries = %w[true false nil 1.5 :a 1 -1 'a'].map { |key| [key, 1, "Integer"] }
        entries += [true, false].map { |value| [":a", value, "bool"] }
        cases = entries.product(["clear", "delete(KEY)", "shift", "replace({})"], ["h", "h.dup", "h.clone"])
        draft = cases.map.with_index { |((_, _, type), _, _), i| "  def item#{i}: () -> #{type}" }
        body = cases.map.with_index do |((key, value, _), edit, source), i|
          "  def item#{i}; h = {#{key} => #{value}}; other = #{source}; other.#{edit.sub('KEY', key)}; h[#{key}]; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map { |i| i + 2 if cases[i].last == "h" }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_unrelated_literals_do_not_forget_a_hash_or_keep_an_overwritten_alias
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        inserts = ["nil", "1", "true", ":ok", "'fine'", "h", "x = 1", "x = nil", "x = []", "x = [h, 1]", "x = {item: h}", "x = (1)"]
        cases = inserts.product(["h", "h.dup"], ["", "other = nil;"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(insert, source, reset), i|
          "  def item#{i}; h = {a: 1}; other = #{source}; #{insert}; #{reset} h.default_proc = ->(_,_) { 'tea' }; other&.[](:x) || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map { |i| i + 2 if cases[i][1] == "h" && cases[i].last.empty? }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_captured_default_is_a_question_only_for_a_possible_mismatch
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = ["[]", "[1]", "items"].product(["h", "h.dup"], [":a", ":missing"], ["'tea'", "1"])
        draft = cases.each_index.map { |i| "  def item#{i}: (Array[Integer]) -> Integer" }
        body = cases.map.with_index do |(source, copy, key, value), i|
          "  def item#{i}(items); h = {a: 1}; other = #{copy}; #{source}.each { h.default_proc = ->(_,_) { #{value} } }; other[#{key}] || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        assert_equal [12, 20], out.string.scan(/box\.rb:(\d+):\d+: Review Hash#default: Does each yield/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_filter_writes_the_default_only_if_it_yields
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = %w[select filter reject].product([true, false], ["{}", "{a: 1}", "{a: 1, b: 2}"], %w[h copy])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(method, value, source, read), i|
          "  def item#{i}; h = #{source}; copy = h.#{method} { h.default_proc = ->(_,_) { 'tea' }; #{value} }; #{read}[:x] || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map { |i| i + 2 if cases[i][2] != "{}" && cases[i].last == "h" }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_filters_make_a_new_hash_without_the_original_default
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = %w[select filter reject].product([true, false], ["h[:x]", "copy[:a]", "copy[:x]", "copy[:x] || 1"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(method, value, read), i|
          "  def item#{i}; h = {a: 1}; h.default = 2; copy = h.#{method} { #{value} }; #{read}; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map do |i|
          method, value, read = cases[i]
          dropped = method == "reject" ? value : !value
          i + 2 if read == "copy[:x]" || (read == "copy[:a]" && dropped)
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_derived_hash_may_keep_the_default_of_the_original
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        copies = ["h.compact", "h.to_h", "h.to_hash", "h.merge({})", "h.merge({missing: 4})", "h.dup", "h.clone",
                  "h.merge(b: 2)", "h.merge({b: 2})", "h.merge(missing: 4)", "h.merge(**{b: 2})", "h.merge(**{missing: 4})",
                  "h.merge(**{b: 2}, c: 3)", "h.merge({**{b: 2}, c: 3})"]
        edits = ["", "h.default = 4;", "copy.default = 5;"]
        cases = copies.product(edits, ["missing", "a", "b"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(copy, edit, key), i|
          "  def item#{i}; h = {a: 1, b: nil}; h.default_proc = ->(h,k) { 'tea' }; copy = #{copy}; #{edit} copy[:#{key}] || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map do |i|
          copy, edit, key = cases[i]
          next if edit.start_with?("copy") || (%w[h.to_h h.to_hash].include?(copy) && !edit.empty?)

          i + 2 if (key == "missing" && !copy.include?("missing:")) || (key == "b" && copy == "h.compact")
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_replace_copies_a_default_but_does_not_share_later_writes
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        defaults = ["", "donor.default = 7;", "donor.default_proc = ->(h,k) { 'tea' };"]
        cases = defaults.product(["h", "h.dup", "h.clone"], ["", "donor.default = 3;", "other.default = 9;", "other.clear;"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(write, source, later), i|
          "  def item#{i}; h = {a: 1}; h.default = 4; donor = {b: 2}; #{write} other = #{source}; other.replace(donor); #{later} h[:missing]; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map do |i|
          write, source, later = cases[i]
          i + 2 if source == "h" && !write.include?("7") && !later.start_with?("other.default")
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_a_missing_key_uses_the_default_of_its_own_hash
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        writes = ["default_proc = ->(h,k) { 'tea' }", "default_proc = ->(h,k) { 2 }", "default = 2"]
        cases = writes.product(["h", "h.dup", "h.clone"], ["h[:b]", "h[:b] || 0", "h.fetch(:b, 1)", "h[:a]"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(write, source, read), i|
          "  def item#{i}; h = {a: 1}; other = #{source}; other.#{write}; #{read}; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map do |i|
          write, source, read = cases[i]
          wrong = source == "h" ? write.include?("tea") && read.start_with?("h[:b]") : read == "h[:b]"
          i + 2 if wrong
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_missing_keys_in_a_visible_hash
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        missing = ["{ 1 => 2 }[0]", "h = { 1 => 2 }; h[0]", "{ 1 => 2 }.freeze[0]", "{ 1 => 2 }.reject { true }[1]",
                   "{ 1 => 2 }.merge({ 2 => 3 })[0]", "[1].to_h { |v| [v, v] }[2]"]
        safe = ["{ 1 => 2 }[1]", "h = { 1 => 2 }; h[1]", "{ 1 => 2 }.freeze[1]", "{ 1 => 2 }.merge({ 2 => 3 })[2]",
                "h = { 1 => 2 }; h.key?(0) ? h[0] : 0", "Hash.new(1).merge({ 1 => 2 })[0]", "{ 1 => 2 }[0] || 0"]
        examples = missing + safe
        draft = examples.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = examples.map.with_index { |example, i| "  def item#{i}; #{example}; end" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal missing.each_index.map { _1 + 2 }, out.string.scan(/picker\.rb:(\d+):\d+: Review Hash#\[\]/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_an_array_index_may_be_out_of_bounds
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        reads = %w[[INDEX] .at(INDEX) .delete_at(INDEX) .slice(INDEX) .slice!(INDEX)]
        missing = reads.product([1, -2]).map { |read, i| "[2]#{read.sub('INDEX', i.to_s)}" }
        safe = reads.product([0, -1]).map { |read, i| "[2]#{read.sub('INDEX', i.to_s)}" }
        more = [".shift", ".min { |a, b| a <=> b }", ".max { |a, b| a <=> b }", ".sample(random: Random.new)"]
        missing.concat(more.map { "[2].drop(1)#{_1}" })
        safe.concat(more.map { "[2]#{_1}" })
        %w[.dup .clone .dup.freeze .freeze.dup .clone.dup].each do |copy|
          missing.concat(["[2]#{copy}[1]", "[2].drop(1)#{copy}.first"])
          missing.concat(["[[1].pop(0).first]#{copy}[0]", "[[1].pop(0).first]#{copy}.first"])
          safe.concat(["[2]#{copy}[0]", "[2]#{copy}.first"])
        end
        missing << "label = 'caf\u00e9'; [2][1]"
        missing << "label = 'caf\u00e9'; return [2].at(-2)"
        safe << "[2][0]; { 1 => 2 }[1]"
        safe << "[2].drop(1)[0] || 0"
        %w[.first .last [0] [-1]].product(["", ".dup", ".clone"]).each do |read, outer|
          prefix = "row = [1]; rows = [row]#{outer}; item = rows#{read}"
          missing << "#{prefix}; row.clear; item#{read}"
          missing << "#{prefix}.dup; item.clear; item#{read}"
          missing << "#{prefix}.clone; item.clear; item#{read}"
          missing << "#{prefix}.dup; row.clear; item[1]"
          missing << "#{prefix}; item[1]"
          safe << "#{prefix}; item#{read}"
          safe << "#{prefix}.dup; row.clear; item#{read}"
          safe << "#{prefix}.clone; row.clear; item#{read}"
        end
        examples = missing + safe
        draft = examples.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = examples.map.with_index { |example, i| "  def item#{i}; #{example}; end" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal missing.each_index.map { _1 + 2 }, out.string.scan(/picker\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
        assert_includes out.string, "can the index be out of bounds?"
      end
    end
  end

  def test_draft_pick_returns_through_assignments_and_explicit_returns
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        examples = %w[first last sample min max].flat_map do |method|
          value = "[1].drop(1).#{method}"
          ["return #{value}", "v = #{value}; v", "v = #{value}", "v = #{value}; copy = v; return (copy)",
           "return #{value} if flag; 0", "v = #{value}; return v unless flag; 0", "if flag; #{value}; else; 0; end",
           "v = #{value}; return v if v; 0", "return [1].#{method} if flag; 0", "if flag; [1].#{method}; else; 0; end",
           "return [1].#{method}", "v = #{value}; v || 0", "v = [1].#{method}", "v = #{value}; v = 1; return v"]
        end
        draft = examples.each_index.map { |i| "  def item#{i}: (?bool) -> Integer" }
        body = examples.map.with_index { |example, i| "  def item#{i}(flag = true); #{example}; end" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = examples.each_index.select { _1 % 14 < 7 }.map { _1 + 2 }
        assert_equal expected, out.string.scan(/picker\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check \"lib\"\n  signature \"sig\"\nend\n")
        File.write("lib/item.rb", "class Item\n  def label(n) = n.to_s\nend\n")
        File.write("lib/use.rb", "Item.new.label(1)\n")
        path = "sig/sigfactory/item.rbs"
        saved = "class Item\n  def label: (untyped) -> untyped\nend\n"
        File.write(path, saved)
        hand = "sig/hand/item.rbs"
        File.write(hand, "class Item\n  def label: (String) -> Integer\nend\n")
        out = StringIO.new
        err = StringIO.new
        assert_equal 1, CheckHand.run(root, out, err)
        assert_includes out.string, "lib/item.rb:"
        assert_includes out.string, "lib/use.rb:"
        assert_includes err.string, "Untyped and unseen calls"
        File.write(hand, "class Item\n  def label: (Integer) -> String\nend\n")
        assert_equal 0, CheckHand.run(root, StringIO.new, err)
        File.write("lib/item.rb", "class Item\n  def label(n) = n.to_s\n  alias_method :title, :label\nend\n")
        File.write(hand, "class Item\n  def label: (Integer) -> String\n  def title: (Integer) -> String\nend\n")
        out = StringIO.new
        err = StringIO.new
        assert_equal 3, CheckHand.run(root, out, err)
        assert_includes out.string, "no evidence collected for the result of Item#title"
        assert_includes err.string, "2 of 4"
        File.write(hand, "class Item\n  def label: (\n")
        assert_equal 2, CheckHand.run(root, StringIO.new, err)
        assert_equal saved, File.read(path)
        refute File.exist?(".sigfactory")
      end
    end
  end
end
