# frozen_string_literal: true

# A runner needs both a forwarding path and a public target for each name.
# Use the shop's live evidence with a test class of our own, which gets
# the names from the runner it includes, as a request spec group does.
require "test_helper"
require "sigfactory/contracts"
require "hegel"

class IntegrationReadersTest < Minitest::Test
  include Hegel::Syntax::Methods

  RUNNER = "ActionDispatch::Integration::Runner"

  def test_check_reads_only_the_response_of_the_completed_request
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n", mode: "a")
      File.write(File.join(dir, "test/parcel_delivery_test.rb"), <<~RUBY)
        require "test_helper"
        class ParcelDeliveryTest < ActionDispatch::IntegrationTest
          test "label" do
            get "/orders"
            response.missing_label
            post "/orders"
            response.body
            get "/orders"
            reset!
            response.missing_label
          end
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "spec/requests"))
      File.write(File.join(dir, "spec/rails_helper.rb"), "require \"rspec/rails\"\n")
      File.write(File.join(dir, "app/services/parcel_import.rb"), <<~RUBY)
        class ParcelImport
          def self.get = new
          def process = nil
        end
      RUBY
      File.write(File.join(dir, "spec/requests/delivery_spec.rb"), <<~RUBY)
        require "rails_helper"
        RSpec.describe "delivery", type: :request do
          it "checks the immediate response" do
            post "/orders"
            response.missing_label
            get "/orders"
            response.body
            post "/orders"
            reset!
            response.missing_label
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["5"], out.scan(%r{^spec/requests/delivery_spec\.rb:(\d+):}).flatten, out + err
      assert_equal ["5"], out.scan(%r{^test/parcel_delivery_test\.rb:(\d+):}).flatten, out + err
    end
  end

  def test_open_session_only_promises_a_copy_on_normal_return_without_a_block
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n", mode: "a")
      File.write(File.join(dir, "test/session_copy_test.rb"), <<~RUBY)
        require "test_helper"
        class SessionCopyTest < ActionDispatch::IntegrationTest
          def own_helper = true
          test "the other visitor" do
            visitor = open_session
            visitor.own_helper
            visitor.missing_label
            escaped = open_session { break "other" }
            escaped.upcase
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["7"], out.scan(%r{^test/session_copy_test\.rb:(\d+):}).flatten, out + err
    end
  end

  def test_only_the_checked_code_brings_in_the_test_class
    Dir.mktmpdir do |dir|
      shop = Sigfactory::Workspace.new(dir)
      names = lambda do |files|
        shop.unknown_references(files, Shop.declarations).map { _1.path.delete_prefix("::") }
      end
      refute_includes names.call([]), "ActionDispatch::IntegrationTest"
      refute_includes names.call([]), RUNNER
      File.write(File.join(dir, "parcel_test.rb"), "class ParcelTest < ActionDispatch::IntegrationTest\nend\n")
      assert_includes names.call(["parcel_test.rb"]), "ActionDispatch::IntegrationTest"
    end
  end

  def test_only_names_exclusive_to_the_tests_wait_for_the_test_helper
    Dir.mktmpdir do |dir|
      shop = Sigfactory::Workspace.new(dir)
      Probe.write(dir, "test/parcel_test.rb", "class ParcelTest < ActionDispatch::IntegrationTest; end")
      Probe.write(dir, "app/reader.rb", "def session = ::ActionDispatch::IntegrationTest.new")
      names = %w[::ActionDispatch::IntegrationTest ::ActionDispatch::TestRequest].map { Sigfactory::Facts::Reference.new(path: _1, nesting: []) }
      assert_equal ["ActionDispatch::IntegrationTest"], shop.test_references(["test/parcel_test.rb"], names)
      assert_empty shop.test_references(["test/parcel_test.rb", "app/reader.rb"], names)
      assert_empty shop.test_references(["app/reader.rb"], names)
    end
  end

  def facts
    shop = Shop.facts
    base = shop.outside.find { _1.namespace.name == "ActiveSupport::TestCase" }
    runner = base.namespace.with(name: RUNNER, kind: "module", superclass: nil, includes: [], extends: [], constants: [], defined_methods: [])
    test = base.namespace.with(name: "ActionDispatch::IntegrationTest", superclass: "ActiveSupport::TestCase", includes: [RUNNER], defined_methods: [])
    shop.with(outside: shop.outside + [base.with(namespace: runner), base.with(namespace: test)])
  end

  def declarations(data, pattern = /def (request|response):/, written: {})
    contracts = Sigfactory::Contracts.shipped.select { _1.name.start_with?("actionpack/integration_readers:") }
    outlines = Shop.outlines + Sigfactory::Outline.of("class ParcelTest < ActionDispatch::IntegrationTest\nend\n")
    files = Sigfactory::Signatures.of(data, Shop.declarations, outlines, contracts, written:)
    files.fetch("action_dispatch/integration/runner.rbs").lines.grep(pattern).map(&:strip).sort
  end

  def test_a_reader_on_a_separate_test_class_is_not_the_runners
    workspace = Sigfactory::Workspace.new(".")
    source = "class Sample < Minitest::Test\n  def response = 1\nend"
    extra = { "other.rb" => source }
    assert workspace.replaces_response?(source)
    refute workspace.replaces_response?(source, apart: extra)
    ["class Derived < Sample; end", "class Sample; end", "Other = Sample"].each do |text|
      assert workspace.replaces_response?(source, apart: extra.merge("second.rb" => text))
    end
    ["class Sample < ApplicationIntegrationTest; def response = 1; end",
     "class Sample < Minitest::Test; class_eval { def response = 1 }; end",
     "class Sample < Minitest::Test; def object.response = 1; end",
     "class Sample < Minitest::Test; def response = 1; end; def response = 2"].each do |text|
      assert workspace.replaces_response?(text, apart: { "other.rb" => text })
    end
  end

  def test_a_receive_call_with_a_dynamic_argument_needs_a_matcher_environment
    workspace = Sigfactory::Workspace.new(".")
    data = Struct.new(:test_libraries).new([])
    refute workspace.response_matchers?(data, { "test/helper.rb" => "receive(message)" })
    assert workspace.response_matchers?(data, { "test/helper.rb" => "allow(self).to receive(message)" })
    assert workspace.response_matchers?(data, { "spec/p_spec.rb" => "receive(message)" })
    data.test_libraries = [Struct.new(:feature).new("rspec/mocks")]
    assert workspace.response_matchers?(data, {})
  end

  def test_a_mock_keeps_the_other_request_available
    data = response_facts
    contracts = Sigfactory::Contracts.shipped
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      Dir.mkdir(File.join(dir, "spec"))
      path = "spec/request_spec.rb"
      verbs = lambda do |source|
        File.write(File.join(dir, path), source)
        Sigfactory::ResponseReads.verbs(data, contracts, workspace.written_variables([path], data)).sort
      end
      assert_equal [:get], verbs.call("Transport.any_instance.stubs(:post).raises")
      assert_equal [:post], verbs.call("allow(self).to receive(:get)")
      assert_empty verbs.call("allow(self).to receive(method)")
      assert_empty verbs.call("stubs(:post); expects(:get)")
      assert_empty verbs.call("stubs(:response)")
    end
  end

  def test_a_stub_of_one_request_does_not_change_the_other_verb
    workspace = Sigfactory::Workspace.new(".")
    blocked = Set.new
    refute workspace.replaces_response?("Transport.any_instance.stubs(:post).raises", blocked:)
    assert_equal Set["post"], blocked
    assert workspace.replaces_response?("stubs(method)", blocked:)
    assert workspace.replaces_response?("allow(self).to receive(:response)", blocked:)
    assert workspace.replaces_response?("receive(method)", blocked:)
    refute workspace.replaces_response?("receive(message)", blocked:, matchers: false)
    assert workspace.replaces_response?("stubs(:process)", blocked:, matchers: false)
    assert workspace.replaces_response?("stubs(:post, :response)", blocked:)
  end

  def test_a_known_attribute_list_must_leave_request_methods_alone
    workspace = Sigfactory::Workspace.new(".")
    source = "class Parcel\n  NAMES = [:label, :size]\n  attr_accessor *NAMES\nend"
    known = Sigfactory::Redefined.definitions({ "parcel.rb" => source })
    assert workspace.replaces_response?(source)
    refute workspace.replaces_response?(source, known:)
    changed = source.sub(":label", ":response")
    assert workspace.replaces_response?(changed, known: Sigfactory::Redefined.definitions({ "parcel.rb" => changed }))
  end

  def test_response_replacements_in_code_and_in_comments
    workspace = Sigfactory::Workspace.new(".")
    refute workspace.response_replacement?("# 日本語\n# stub_const('ActionDispatch', Other)\n")
    assert workspace.response_replacement?("# 日本語\nstub_const('ActionDispatch', Other)\n")
    assert workspace.response_replacement?("ActionDispatch # comment\n  = Other")
    assert workspace.response_replacement?("eval(\"# comment\\n@response = nil\")")
    assert workspace.response_replacement?("def broken(\n# @response = nil")
  end

  def test_a_visible_replacement_takes_the_type_away
    changed = Sigfactory::Workspace::RESPONSE_REPLACEMENT
    [
      "@response = :other", "instance_variable_set(:@response, 1)",
      "ActionDispatch::Integration::Session.prepend(Other)",
      "module ActionDispatch::Integration::Session::ActionDispatch; end",
      "ActionDispatch::Integration::Session.const_set(%s[ActionDispatch], Other)",
      "stub_const(ActionDispatch, :TestResponse, Replacement)",
      "stub_const('ActionDispatch', Other)", "def TestResponse.new = 1",
      "(other, ActionDispatch) = pair", "APP_SESSIONS.clear"
    ].each { assert_match changed, _1 }
    [
      "@response.body", "ActionDispatch::Integration::Session.new(app)",
      "stub_const(Other, :LIMIT, 3)", "stub_const('Shipping::LIMIT', 3)"
    ].each { refute_match changed, _1 }
  end

  def test_other_ways_to_replace_the_forwarded_reader
    workspace = Sigfactory::Workspace.new(".")
    ["alias response other", "attr :response", "stubs(:response).returns(1)",
     "expects(:response)", "stub(:response, 1)", "allow(self).to receive(:response)",
     "receive_messages(response: 1)", "stubs(name)", "stubs(:copy_session_variables!)",
     "allow(self).to receive(:get)", "stub(:post, nil)", "expects(:process)"].each do |source|
      assert workspace.replaces_response?(source), source
    end
    ["alias other response", "attr :other", "stubs(:other)", "receive(:other)"].each do |source|
      refute workspace.replaces_response?(source), source
    end
  end

  def test_nested_replacements_in_request_groups
    overrides = [
      "let(:response) { 1 }", "subject(:response) { 1 }", "def response = 1",
      "define_method(:response) { 1 }", "include Replacement",
      "let(:get) { 1 }", "def post(*) = nil", "def process(*) = nil"
    ]
    groups = [
      "describe 'nested' do; %s; end", "context 'nested' do; %s; end",
      "shared_examples 'nested' do; %s; end; include_examples 'nested'"
    ]
    data = response_facts
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      Dir.mkdir(File.join(dir, "spec"))
      path = "spec/request_spec.rb"
      replaced = lambda do |source|
        File.write(File.join(dir, path), source)
        written = workspace.written_variables([path], data)
        Sigfactory::ResponseReads.verbs(data, Sigfactory::Contracts.shipped, written).empty?
      end
      refute replaced.call("# stub_const('ActionDispatch', Other)\nRSpec.describe 'orders', type: :request do; it { response.body }; end")
      missed = groups.product(overrides).reject do |group, override|
        definition = "module Replacement; def response = 1; end" if override == "include Replacement"
        replaced.call("#{definition}\nRSpec.describe 'orders', type: :request do; #{group % override}; end")
      end
      assert_empty missed
      %w[Runner#method_missing Runner#respond_to_missing? Runner#integration_session
         Runner#create_session Runner#response Runner#get Session#post Session#process Session#reset! Session#response Session.new].each do |key|
        owner, name = key.split(/[.#]/)
        kind = owner == "Runner" ? "module" : "class"
        prefix = key.include?(".") ? "self." : ""
        assert replaced.call("#{kind} ActionDispatch::Integration::#{owner}; def #{prefix}#{name} = 1; end"), key
      end
      %w[new from_response].each do |name|
        assert replaced.call("class ActionDispatch::TestResponse; def self.#{name} = 1; end"), name
      end
    end
  end

  def response_facts
    shop = facts
    base = shop.outside.find { _1.namespace.name == "ActiveSupport::TestCase" }
    response = base.with(namespace: base.namespace.with(name: "ActionDispatch::TestResponse", defined_methods: []))
    outside = shop.outside.select { ["ActiveSupport::TestCase", RUNNER, "ActionDispatch::IntegrationTest"].include?(_1.namespace.name) }
    shop.with(check_tests: true, models: [], namespaces: [], outside: outside + [response])
  end

  def test_the_response_is_not_promised_outside_the_immediate_read
    data = response_facts
    pattern = /def response:/
    assert_equal ["def response: () -> untyped"], declarations(data, pattern)
    missing = data.typed_methods.reject { _1.owner == "ActionDispatch::Integration::Session" && _1.name == "response" }
    assert_empty declarations(data.with(typed_methods: missing), pattern)
    contracts = Sigfactory::Contracts.shipped
    verbs = ->(facts, written = {}) { Sigfactory::ResponseReads.verbs(facts, contracts, written).sort }
    assert_equal [:get, :post], verbs.call(data)
    assert_empty verbs.call(data.with(check_tests: false))
    assert_empty verbs.call(data.with(typed_methods: missing))
    assert_empty verbs.call(data, { "#{RUNNER}#response" => "test/helper.rb" })
    assert_equal [:post], verbs.call(data, { "#{RUNNER}#get" => "test/helper.rb" })
    changed = data.typed_methods.map do |entry|
      entry.owner == RUNNER && entry.name == "post" ? entry.with(defined_by: "elsewhere") : entry
    end
    assert_equal [:get], verbs.call(data.with(typed_methods: changed))
    %w[ActionDispatch::Integration::Runner#method_missing ActionDispatch::Integration::Runner#respond_to_missing?
       ActionDispatch::Integration::Runner#integration_session ActionDispatch::Integration::Runner#create_session
       ActionDispatch::Integration::Runner#copy_session_variables! ActionDispatch::Integration::Session#reset!
       ActionDispatch::Integration::Session#process ActionDispatch::TestResponse.from_response].each do |key|
      assert_empty verbs.call(data.with(bodies: data.bodies.reject { _1.key == "#{key}@0" })), key
    end
  end

  def test_a_direct_runner_method_needs_its_own_reviewed_body
    data = response_facts
    contracts = Sigfactory::Contracts.shipped
    key = "#{RUNNER}#get@0"
    premise = contracts.flat_map(&:premises).find { _1.key == key }
    methods = data.typed_methods.map do |entry|
      entry.owner == RUNNER && entry.name == "get" ? entry.with(defined_as: "def", defined_by: nil) : entry
    end
    direct = data.with(typed_methods: methods)
    assert_equal [:post], Sigfactory::ResponseReads.verbs(direct, contracts, {})
    updated = direct.bodies.map do |body|
      body.key == key ? body.with(state: "active", digest: premise.bodies.first) : body
    end
    assert_equal [:get, :post], Sigfactory::ResponseReads.verbs(direct.with(bodies: updated), contracts, {}).sort
    changed = updated.map { |body| body.key == key ? body.with(digest: "0" * 64) : body }
    assert_equal [:post], Sigfactory::ResponseReads.verbs(direct.with(bodies: changed), contracts, {})
  end

  def test_each_name_needs_its_own_live_reader
    # Only the two test classes take part in forwarding. Keep the full shop's
    # declarations for the integration checks outside this property.
    shop = facts
    data = shop.with(models: [], namespaces: [], outside: shop.outside.select { ["ActiveSupport::TestCase", RUNNER, "ActionDispatch::IntegrationTest"].include?(_1.namespace.name) })
    names = %w[request response]
    assert_equal names.map { "def #{_1}: () -> untyped" }, declarations(data)
    Hegel.test(test_cases: 20, seed: 9) do |tc|
      missing = tc.draw(sampled_from(names))
      wrong = tc.draw(sampled_from([nil, "@other", "@parcel"]))
      readers = data.typed_methods.map do |entry|
        entry.owner == "ActionDispatch::Integration::Session" && entry.name == missing ? entry.with(reads: wrong) : entry
      end
      assert_equal ["def #{(names - [missing]).first}: () -> untyped"], declarations(data.with(typed_methods: readers))
    end
  end

  def test_forwarding_needs_the_same_public_parameters
    shop = facts
    data = shop.with(models: [], namespaces: [], outside: shop.outside.select { ["ActiveSupport::TestCase", RUNNER, "ActionDispatch::IntegrationTest"].include?(_1.namespace.name) })
    pattern = /def (flash|session|process):/
    names = %w[flash process session]
    expected = declarations(data, pattern)
    assert_equal names, expected.map { _1[/def (\w+):/, 1] }
    extra = %w[query body].map { Sigfactory::Facts::Parameter.new(kind: "key", name: _1) }
    extended = data.typed_methods.map do |entry|
      next entry unless entry.owner == "ActionDispatch::Integration::Session" && entry.name == "process"

      entry.with(parameters: entry.parameters + extra)
    end
    assert_match(/\?query: untyped, \?body: untyped\) -> untyped$/, declarations(data.with(typed_methods: extended), /def process:/).first)
    Hegel.test(test_cases: 20, seed: 12) do |tc|
      missing = tc.draw(sampled_from(names))
      other = data.typed_methods.find { _1.owner == "ActionDispatch::Integration::Session" && _1.name == (missing == "process" ? "flash" : "process") }
      changed = data.typed_methods.map do |entry|
        next entry unless entry.owner == other.owner && entry.name == missing

        tc.draw(sampled_from([true, false])) ? entry.with(state: "absent") : entry.with(parameters: other.parameters)
      end
      assert_equal expected.reject { _1.start_with?("def #{missing}:") }, declarations(data.with(typed_methods: changed), pattern)
    end
    assert_empty declarations(data.with(bodies: nil), pattern)
  end

  def test_only_a_public_method_can_receive_the_forwarded_call
    require "sigfactory/definitions"
    base = Class.new { def parcel = nil }
    child = Class.new(base)
    assert_equal base, Sigfactory::Definitions.public_target(child, :parcel).owner
    child.send(:private, :parcel)
    assert_nil Sigfactory::Definitions.public_target(child, :parcel)
    child.send(:protected, :parcel)
    assert_nil Sigfactory::Definitions.public_target(child, :parcel)
  end

  def test_no_path_or_reader_evidence_gives_no_name
    data = facts
    assert_empty declarations(data.with(typed_methods: nil))
    methods = data.bodies.select { _1.key.start_with?("ActionDispatch::Integration::Runner#") && !_1.key.end_with?("#copy_session_variables!@0") }
    methods.reject! { |body| %w[ActionDispatch::Integration::Runner#get@0 ActionDispatch::Integration::Runner#post@0].include?(body.key) }
    assert_equal 4, methods.size
    methods.each { |body| assert_empty declarations(data.with(bodies: data.bodies - [body])) }
  end
end
