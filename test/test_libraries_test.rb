# frozen_string_literal: true

require_relative "test_helper"

# The libraries a test helper requires. The shop's bundle holds
# rspec-expectations and rspec-mocks in its test group, which its boot in
# development does not load. Reflect requires the files a helper names once
# every other fact is read, and the spec groups include the modules
# rspec-core mixes into every group.
class TestLibrariesTest < Minitest::Test
  def test_custom_matchers_keep_helpers_on_their_own_instances
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_tests = true" }
      FileUtils.mkdir_p(File.join(dir, "spec"))
      File.write(File.join(dir, "spec/spec_helper.rb"), "require \"rspec/expectations\"\n")
      File.write(File.join(dir, "spec/order_spec.rb"), <<~SPEC)
        RSpec::Matchers.define :cost_coins do |amount|
          def price(n)
            return price(n - 1) if n > 1
            Order.new
          end
          match do |order|
            price(amount) == order
          end
          failure_message do
            price(amount).to_s
          end
        end
        RSpec::Matchers.define :be_paid do
          def paid
            price(2)
          end
          match { paid }
        end
        Object.new.price(2)
      SPEC
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      files = Dir.glob(File.join(dir, "sig/sigfactory/sigfactory/matcher*.rbs"))
      assert_equal 2, files.size, files.inspect
      _, out, err = Shop.sigfactory(dir, "check")
      messages = (out + err).lines.grep(/order_spec.rb:/)
      assert_equal [15,19], messages.map { _1[/order_spec.rb:(\d+)/, 1].to_i }.sort, messages.join
    end
  end

  def test_custom_matchers_need_a_literal_and_the_loaded_dsl
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_tests = true" }
      FileUtils.mkdir_p(File.join(dir, "spec"))
      File.write(File.join(dir, "spec/spec_helper.rb"), "require \"rspec/expectations\"\n")
      File.write(File.join(dir, "spec/order_spec.rb"), <<~SPEC)
        RSpec::Matchers.define :cost_coins do |amount|
          match { |order| order.total == amount }
        end
        RSpec::Matchers.define_negated_matcher :avoid_price, :cost_coins
        RSpec::Matchers.define name do
          raise
        end
        RSpec.describe Order do
          it "checks the price" do
            expect(Order.new).to cost_coins(3)
            expect(Order.new).to avoid_price(4)
          end
        end
      SPEC
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      text = File.read(File.join(dir, "sig/sigfactory/r_spec/matchers.rbs"))
      %w[cost_coins avoid_price].each { |name| assert_includes text, "def #{name}: (*untyped, **untyped)" }
      _, out, = Shop.sigfactory(dir, "untyped", "--all")
      assert_includes out, "the name is not a literal"
    end
  end

  def test_a_module_alone_does_not_enable_a_group
    require "sigfactory/reflect"
    refute Sigfactory::Reflect.registered_group?(nil, "Enumerable", "mailbox")
    refute Sigfactory::Reflect.registered_group?([[Enumerable, { type: :request }]], "Enumerable", "mailbox")
    refute Sigfactory::Reflect.registered_group?([[Enumerable, { type: :mailbox, slow: true }]], "Enumerable", "mailbox")
    assert Sigfactory::Reflect.registered_group?([[Enumerable, { type: :mailbox }]], "Enumerable", "mailbox")
  end

  # What a gem beside rspec-rails gives to spec groups, as Capybara and
  # Parslet do: a module it registers for a type, a group method, and a
  # matcher that a file defines which only one spec requires.
  def test_a_library_gives_spec_groups_the_names_it_registers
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
        require "rspec/core"
        require "parcel_browser"
        module ParcelBrowser::Fast
          def fast_lane = 1
        end
        RSpec.configure do |config|
          config.include ParcelBrowser::Desk, type: :feature
          config.include ParcelBrowser::Fast, :fast
          config.alias_example_group_to :feature, type: :feature
        end
      RUBY
      File.write(File.join(lib, "parcel_browser/matchers.rb"), "require \"rspec/expectations\"\nRSpec::Matchers.define(:weigh) { |grams| match { |parcel| parcel == grams } }\n")
      File.open(File.join(dir, "config/initializers/parcel_browser.rb"), "w") do |file|
        file.puts "spec = Gem::Specification.load(Rails.root.join(\"gems/parcel_browser/parcel_browser.gemspec\").to_s)"
        file.puts "spec.activate unless Gem.loaded_specs.key?(\"parcel_browser\")"
      end
      FileUtils.mkdir_p(File.join(dir, "spec"))
      File.write(File.join(dir, "spec/rails_helper.rb"), "require \"rspec/rails\"\nrequire \"parcel_browser/rspec\"\n")
      File.write(File.join(dir, "spec/desk_spec.rb"), <<~SPEC)
        require "rails_helper"
        require "parcel_browser/matchers"
        RSpec.feature "a desk", type: :feature do
          it "opens" do
            expect(desk("a")).to weigh(3)
            fast_lane
            no_such_name
          end
        end
        RSpec.describe "no desk" do
          it("is refused") { desk("a") }
        end
      SPEC
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      facts = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))["test_libraries"]
      included = facts.to_h { [_1["feature"], _1["includes"].map { |row| row.values_at("type", "module") }] }
      assert_equal [["feature", "ParcelBrowser::Desk"]], included.fetch("parcel_browser/rspec"), facts.map { _1.slice("feature", "skipped", "error") }.inspect
      assert_includes included.fetch("rspec/rails"), [nil, "RSpec::Rails::Matchers"]
      refused = out.lines.grep(%r{\Aspec/}).map { _1[/\Aspec\/desk_spec.rb:(\d+).*does not have method `([^`]+)`/] && [$1.to_i, $2] }
      assert_equal [[6, "fast_lane"], [7, "no_such_name"], [11, "desk"]], refused, [out, err].join("\n---\n")
    end
  end

  # RSpec can run one file alone, and then no other spec file has run: what
  # a sibling requires, and the configuration of a helper the file does not
  # load, are not there.
  def test_a_group_has_what_its_own_file_loads
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "spec/requests"))
      FileUtils.mkdir_p(File.join(dir, "spec/support"))
      rails = "RSpec::Rails::RequestExampleGroup"
      texts = {
        "spec/spec_helper.rb" => "require \"rspec/core\"\n",
        "spec/rails_helper.rb" => <<~RUBY,
          require "spec_helper"
          require "rspec/rails"
          Dir[Rails.root.join("spec/support/**/*.rb")].sort.each { |file| require file }
          RSpec.configure do |config|
            config.infer_spec_type_from_file_location!
          end
        RUBY
        "spec/support/parcels.rb" => "module Parcels\nend\nRSpec.configure { |config| config.include Parcels }\n",
        "spec/requests/all_spec.rb" => "require \"rails_helper\"\nRSpec.describe \"all\" do\nend\n",
        "spec/requests/typed_spec.rb" => "require \"spec_helper\"\nrequire \"rspec/rails\"\nRSpec.describe \"typed\", type: :request do\nend\nRSpec.describe \"by folder\" do\nend\n",
        "spec/requests/core_spec.rb" => "require \"spec_helper\"\nRSpec.describe \"core\", type: :request do\nend\n",
        "spec/requests/late_spec.rb" => "RSpec.describe \"late\", type: :request do\nend\nrequire \"rails_helper\"\n"
      }
      texts.each { |path, text| File.write(File.join(dir, path), text) }
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, [out, err].join("\n")
      facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
      reasons = {}
      found = Sigfactory::Workspace.new(dir).outlines(facts, texts.keys, group_reasons: reasons)
      groups = found.select { _1.name.start_with?("Sigfactory::Specs::") }
      given = groups.map { |row| [row.includes.map(&:path).include?(rails), row.includes.map(&:path).include?("RSpec::Rails::Matchers"), row.includes.map(&:path).include?("Parcels")] }
      # The files in order: all, core, late, and the two groups of typed.
      assert_equal [[true, true, true], [false, false, false], [false, false, false], [true, true, false], [false, true, false]], given
      assert_equal %w[spec/requests/core_spec.rb:2 spec/requests/late_spec.rb:1 spec/requests/typed_spec.rb:5], reasons.keys.sort
    end
  end

  def test_a_group_uses_the_helper_rule_only_for_a_missing_type_and_reviewed_bodies
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      helper = "spec/rails_helper.rb"
      path = "spec/requests/order_spec.rb"
      FileUtils.mkdir_p(File.join(dir, "spec/requests"))
      File.write(File.join(dir, helper), "require \"rspec/rails\"\n")
      File.write(File.join(dir, ".rspec"), "--require rails_helper\n")
      File.write(File.join(dir, path), <<~SPEC)
        RSpec.describe Order do
          context "when paid" do
          end
        end
        RSpec.describe Order, type: :helper do
        end
        RSpec.describe Order, type: kind do
        end
      SPEC
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, [out, err].join("\n")
      facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
      reasons = {}
      names = lambda do |given|
        reasons.clear
        found = Sigfactory::Workspace.new(dir).outlines(given, [helper, path], group_reasons: reasons)
        found.filter_map do |row|
          next unless row.name.start_with?("Sigfactory::Specs::")

          row.includes.map(&:path).grep(/ExampleGroup$/)
        end
      end
      plain = Sigfactory::Workspace.new(dir).outlines(facts, [helper, path]).find { _1.name.start_with?("Sigfactory::Specs::") }
      assert_includes plain.includes.map(&:path), "RSpec::Rails::Matchers"
      # Each group module brings the concerns it depends on ahead of it.
      request = ["RSpec::Rails::RailsExampleGroup", "RSpec::Rails::RequestExampleGroup"]
      explicit = ["RSpec::Rails::RailsExampleGroup", "RSpec::Rails::HelperExampleGroup"]
      assert_equal [[], [], explicit, []], names.call(facts)
      assert_includes reasons.keys, "#{path}:1"
      File.open(File.join(dir, helper), "a") { _1.puts "RSpec.configure do |config|\n  config.infer_spec_type_from_file_location!\nend" }
      assert_equal [request, [], explicit, []], names.call(facts)
      assert_equal ["#{path}:7"], reasons.keys
      changed = facts.test_libraries.map { |lib| lib.with(group_bodies: lib.group_bodies.map { _1.with(digest: "0" * 64) }) }
      assert_equal [[], [], [], []], names.call(facts.with(test_libraries: changed))
      assert_match(/RSpec::Rails/, reasons.fetch("#{path}:1"))
      File.open(File.join(dir, helper), "a") { _1.puts "RSpec.configure { |c| c.define_derived_metadata { |m| m[:type] = :helper } }" }
      assert_equal [[], [], [], []], names.call(facts)
      assert_match(/derived metadata/, reasons.fetch("#{path}:5"))
    end
  end

  RAILS_HELPER = <<~RUBY
    require "rspec/rails"
    require_relative "support/mocks"
  RUBY

  SPEC = <<~RUBY
    RSpec.describe Order do
      it "reads the matchers and the mocks" do
        order = Order.new
        allow(order).to receive(:total).and_return(3)
        expect(order.total).to eq(3)
        expect(order).not_to be_nil
        no_such_helper
      end
    end
  RUBY

  # The rspec gems are required only where a test helper requires them,
  # and the step adds to its own section alone: without the helper, the
  # facts are the same but for it. Rails' own test helper is never
  # required, since it can change a database.
  def test_a_helpers_requires_change_no_other_fact
    Dir.mktmpdir do |with|
      Dir.mktmpdir do |without|
        [with, without].each { Shop.copy(_1, database: true) }
        FileUtils.mkdir_p(File.join(with, "spec/support"))
        File.write(File.join(with, "spec/rails_helper.rb"), RAILS_HELPER)
        File.write(File.join(with, "spec/support/mocks.rb"), "require \"rspec/mocks\"\nrequire \"no/such/file\"\n")
        found, none = [with, without].map do |dir|
          status, out, err = Shop.sigfactory(dir, "facts")
          assert_equal 0, status, [out, err].join("\n---\n")
          JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))
        end
        rails = { "feature" => "rails/test_help", "helper" => "test/test_helper.rb", "gem" => "railties",
                  "skipped" => "it is a file of a Rails component, whose test parts come from contracts, not from a require", "error" => nil, "modules" => [], "outside" => [], "group_modules" => [], "group_bodies" => [], "group_dependencies" => {}, "patch_methods" => [], "patch_bodies" => [], "patches" => [], "includes" => [] }
        assert_equal [rails], none["test_libraries"].map { _1.except("named", "changed") }
        # The fixtures that the helper mixes into the class of the tests.
        names = none["test_libraries"].first.slice("named", "changed").transform_values { |all| all.map { _1.dig("namespace", "name") } }
        assert_equal({ "named" => %w[ActiveRecord::TestFixtures ActiveRecord::TestFixtures::ClassMethods], "changed" => %w[ActiveSupport::TestCase] }, names)
        rows = found["test_libraries"].map { _1.slice("feature", "helper", "gem", "skipped", "error", "modules") }
        assert_equal [rails.slice("feature", "helper", "gem", "skipped", "error", "modules"),
                      { "feature" => "rspec/rails", "helper" => "spec/rails_helper.rb", "gem" => "rspec-rails", "skipped" => nil, "error" => nil, "modules" => ["RSpec::Matchers"] },
                      { "feature" => "rspec/mocks", "helper" => "spec/support/mocks.rb", "gem" => "rspec-mocks", "skipped" => nil, "error" => nil, "modules" => ["RSpec::Mocks::ExampleMethods"] },
                      { "feature" => "no/such/file", "helper" => "spec/support/mocks.rb", "gem" => nil, "skipped" => "it is no lib file of a gem in the app's bundle", "error" => nil, "modules" => [] }], rows
        assert_equal none.except("test_libraries"), found.except("test_libraries")
      end
    end
  end

  def test_the_adapter_supplies_mocks_without_a_require_of_mocks
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "spec"))
      File.write(File.join(dir, "spec/rails_helper.rb"), "require \"rspec/rails\"\n")
      %w[:rspec :mocha choice].each do |choice|
        File.write(File.join(dir, "spec/spec_helper.rb"), "RSpec.configure { |c| c.mock_with #{choice} do |m| m.verify_partial_doubles = true end }\n")
        status, out, err = Shop.sigfactory(dir, "facts")
        assert_equal 0, status, [out, err].join("\n---\n")
        rows = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))["test_libraries"]
        assert_equal choice == ":rspec", rows.flat_map { _1.fetch("modules") }.include?("RSpec::Mocks::ExampleMethods"), rows.map { _1.except("outside") }.inspect
        next unless choice == ":rspec"

        # The first require described Support before the adapter
        # installed the loader. The final description has to replace it.
        support = rows.flat_map { _1.fetch("changed") }.find { _1.dig("namespace", "name") == "RSpec::Support" }
        assert_includes support.fetch("namespace").fetch("defined_methods").map { _1.fetch("name") }, "require_rspec_mocks"
      end
    end
  end

  # Every matcher and mock the spec calls passes; the one missing name is
  # refused. Where a file names another mock framework, the mocks are not
  # mixed in, and each call of them is refused.
  def test_the_groups_answer_the_matchers_and_the_mocks
    [nil, "RSpec.configure do |config|\n  config.mock_with :mocha\nend\n"].each do |config|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, "Steepfile"), File.read(File.join(dir, "Steepfile")).sub(/^(  check .*)$/) { "#{$1}, \"spec\"" })
        FileUtils.mkdir_p(File.join(dir, "spec/models"))
        File.write(File.join(dir, "spec/models/order_spec.rb"), SPEC)
        File.write(File.join(dir, "spec/rails_helper.rb"), "require \"rspec/expectations\"\nrequire \"rspec/mocks\"\n")
        File.write(File.join(dir, "spec/spec_helper.rb"), config) if config
        File.write(File.join(dir, "sig/rspec.rbs"), <<~RBS)
          module RSpec
            def self.describe: (*untyped) ?{ () -> untyped } -> untyped
            def self.configure: () { (untyped) -> untyped } -> untyped
          end
        RBS
        _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
        names = out.lines.grep(%r{\Aspec/}).map { _1[/does not have method `([^`]+)`/, 1] }
        assert_equal config ? %w[allow receive no_such_helper] : %w[no_such_helper], names, [out, err].join("\n---\n")
      end
    end
  end

  def test_the_mock_host_and_the_constructors_are_checked_together
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_tests = true" }
      FileUtils.mkdir_p(File.join(dir, "spec/models"))
      File.write(File.join(dir, "spec/models/order_spec.rb"), SPEC)
      File.write(File.join(dir, "spec/rails_helper.rb"), <<~RUBY)
        require "rspec/rails"
        require "rspec/mocks"
        # config.mock_with :mocha
        RSpec.configure { |c| c.mock_with :rspec }
      RUBY
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join("\n---\n")
      methods = File.read(File.join(dir, "sig/sigfactory/r_spec/mocks/example_methods.rbs"))
      assert_match(/def allow: .* -> ::RSpec::Mocks::AllowanceTarget$/, methods)
      assert_match(/def allow_any_instance_of: .* -> ::RSpec::Mocks::AnyInstanceAllowanceTarget$/, methods)
      assert_match(/def receive: .* -> ::RSpec::Mocks::Matchers::Receive$/, methods)
    end
  end

  def test_a_stub_on_the_class_of_a_mock_result_can_replace_the_constructor
    workspace = Sigfactory::Workspace
    %w[allow(:item) allow_any_instance_of(String) receive(:item)].each do |call|
      line = "allow(#{call}.class).to receive(:new).and_return(42)"
      assert_equal "spec.rb", workspace.mock_stub("spec.rb" => line)
    end
    direct = "allow(Parcel).to receive(:new).with(1).and_return(item)"
    assert_nil workspace.mock_stub("spec.rb" => direct)
    ["Parcel = allow(:x).class", 'stub_const("Parcel", receive(:x).class)'].each do |change|
      assert workspace.mock_stub("spec.rb" => direct, "helper.rb" => change)
    end
    assert workspace.mock_stub("spec.rb" => 'expect(target).to receive(:"n\x65w")')
    assert workspace.mock_stub("spec.rb" => "allow(self).to receive(:allow)")
    assert workspace.mock_stub("spec.rb" => "allow(target).to receive_messages(new: 12)")
  end

  def test_mocks_can_replace_a_constructor_without_a_receive_matcher
    receiver = "allow(:parcel).class.superclass"
    [
      "#{receiver}.stub_chain(:new).and_return(42)",
      "receive(:price).class.stub_chain(:new).and_return(42)",
      "#{receiver}.method(:stub).call(:new).and_return(42)",
      "#{receiver}.public_send(:stub, :new).and_return(42)",
      'klass.method(:"st\x75b").call(:new).and_return(42)',
      "RSpec::Mocks.space.proxy_for(#{receiver}).add_simple_stub(:new, 42)",
      "RSpec::Mocks.space.proxy_for(#{receiver}).add_message_expectation(:new).twice.and_return(42)",
      "stubs.stub_object(Object, :new) { |*| 42 }"
    ].each do |line|
      assert_equal "spec.rb", Sigfactory::Workspace.mock_stub("spec.rb" => line), line
    end
    assert_nil Sigfactory::Workspace.mock_stub("spec.rb" => "allow(Parcel).to receive(:price).and_return(42)")
  end

  def test_an_expectation_adapter_can_supply_mock_methods_too
    workspace = Sigfactory::Workspace
    unchanged = "RSpec.configure { |config| config.expect_with :rspec }"
    assert_nil workspace.mock_stub("helper.rb" => unchanged)
    ["expect_with ParcelAssertions", "expect_with :rspec, ParcelAssertions"].each do |choice|
      assert workspace.mock_stub("helper.rb" => "RSpec.configure { |config| config.#{choice} }")
    end
    ["expectation_framework = ParcelAssertions", "expectation_frameworks << ParcelAssertions"].each do |choice|
      assert workspace.mock_changed?("RSpec.configuration.#{choice}", workspace::MOCKS_CHANGED)
    end
    assert workspace.mock_stub("spec.rb" => "allow(target).to method(:receive).call(:new)")
    assert workspace.mock_changed?("RSpec::Mocks.allow_message(subject, :new) { 42 }", workspace::MOCKS_CHANGED)
    %w[allow allow_any_instance_of].each do |name|
      pattern = workspace::SPELLED.fetch("RSpec::Mocks::ExampleMethods##{name}")
      assert workspace.mock_changed?("module RSpec::Mocks::TargetDelegationClassMethods; def new(...) = 42; end", pattern)
    end
  end

  def test_the_mock_adapter_or_a_stub_of_an_inherited_constructor_can_answer_instead
    adapter = <<~RUBY
      module RSpec::Core::MockingAdapters::RSpec
        def allow(_) = 53
        def allow_any_instance_of(_) = 59
        def receive(_) = 61
      end
    RUBY
    stub = "allow(RSpec::Mocks::TargetBase).to receive(:new).and_return(42)"
    [adapter, stub].each do |change|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.open(File.join(dir, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.check_tests = true" }
        FileUtils.mkdir_p(File.join(dir, "spec/models"))
        File.write(File.join(dir, "spec/rails_helper.rb"), <<~RUBY)
          require "rspec/rails"
          RSpec.configure { |c| c.mock_with :rspec }
          #{adapter if change == adapter}
        RUBY
        File.write(File.join(dir, "spec/models/order_spec.rb"), <<~RUBY)
          require "rails_helper"
          RSpec.describe Order do
            it do
              #{stub if change == stub}
              allow(Object.new).succ
              allow_any_instance_of(String).succ
              #{'receive(:placed).succ' if change == adapter}
            end
          end
        RUBY
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, [out, err].join("\n---\n")
        methods = File.read(File.join(dir, "sig/sigfactory/r_spec/mocks/example_methods.rbs"))
        refute_match(/def allow(?:_any_instance_of)?: .* -> ::RSpec::Mocks::/, methods)
        if change == adapter
          refute_match(/def receive: .* -> ::RSpec::Mocks::/, methods)
        else
          assert_match(/def receive: .* -> ::RSpec::Mocks::Matchers::Receive$/, methods)
        end
      end
    end
  end

  # A request group answers what an integration test answers: the
  # requests, the response, and the route helpers through its runner. A
  # controller group answers the requests of a controller test, which a
  # concern of its group module brings in.
  def test_the_request_and_controller_groups_answer_their_test_methods
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), File.read(File.join(dir, "Steepfile")).sub(/^(  check .*)$/) { "#{$1}, \"spec\"" })
      File.write(File.join(dir, ".rspec"), "--color\n--require rails_helper\n")
      # The shop has the gem, but normally does not load the engine.
      File.open(File.join(dir, "config/application.rb"), "a") { _1.puts 'require "action_mailbox"' }
      %w[requests controllers mailboxes helpers models].each { FileUtils.mkdir_p(File.join(dir, "spec", _1)) }
      File.write(File.join(dir, "spec/rails_helper.rb"), "require \"rspec/rails\"\nRSpec.configure do |config|\n  config.infer_spec_type_from_file_location!\nend\n")
      FileUtils.mkdir_p(File.join(dir, "app/helpers"))
      File.write(File.join(dir, "app/helpers/parcel_helper.rb"), "module ParcelHelper\n  def parcel_label = 'parcel'\nend\n")
      File.write(File.join(dir, "spec/models/parcel_spec.rb"), <<~RUBY)
        RSpec.describe Order do
          it "has a name" do
            assert true
          end
        end
        RSpec.describe "mail", type: :mailbox do
          it "has the assertions that the fixture support of every group brings in" do
            assert true
          end
        end
      RUBY
      File.write(File.join(dir, "spec/helpers/parcel_helper_spec.rb"), <<~RUBY)
        RSpec.describe ParcelHelper do
          it "names a parcel" do
            parcel_label
            order_path(1)
          end
        end
        RSpec.describe "another helper" do
          it "does not include the parcel helper" do
            parcel_label
          end
        end
      RUBY
      File.write(File.join(dir, "spec/mailboxes/parcel_mailbox_spec.rb"), <<~RUBY)
        RSpec.describe "parcel" do
          it "delivers" do
            expect(process({})).to have_been_delivered
            expect(process({})).not_to have_bounced
          end
        end
      RUBY
      File.write(File.join(dir, "spec/requests/orders_spec.rb"), <<~RUBY)
        RSpec.describe "orders" do
          it "shows" do
            get order_path(1)
            flash
            session
            process :get, order_path(1)
            expect(response.status).to eq(200)
            no_such_helper
          end
        end
      RUBY
      File.write(File.join(dir, "spec/controllers/orders_controller_spec.rb"), <<~RUBY)
        RSpec.describe "orders controller" do
          it "shows" do
            get :show, params: { id: 1 }
            expect(response).to be_successful
            flash
          end
        end
      RUBY
      File.write(File.join(dir, "sig/rspec.rbs"), <<~RBS)
        module RSpec
          def self.describe: (*untyped) ?{ () -> untyped } -> untyped
          def self.configure: () { (untyped) -> untyped } -> untyped
        end
      RBS
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      names = out.lines.grep(%r{\Aspec/}).map { _1[/does not have method `([^`]+)`/, 1] }
      assert_equal %w[no_such_helper parcel_label], names.sort, [out, err].join("\n---\n")
      assert_match(%r{^spec/helpers/parcel_helper_spec.rb:9:.*`parcel_label`}, out)
    end
  end

  # rspec-rails writes `refute` on each group that includes its module, and
  # includes the app's route helpers in a feature group alone, both in a
  # block that no def shows. A model group has none of them.
  def test_a_group_answers_what_the_include_of_its_module_gives_it
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), File.read(File.join(dir, "Steepfile")).sub(/^(  check .*)$/) { "#{$1}, \"spec\"" })
      File.write(File.join(dir, ".rspec"), "--require rails_helper\n")
      %w[features models].each { FileUtils.mkdir_p(File.join(dir, "spec", _1)) }
      File.write(File.join(dir, "spec/rails_helper.rb"), <<~RUBY)
        require "rspec/rails"
        RSpec.configure { |config| config.infer_spec_type_from_file_location! }
      RUBY
      File.write(File.join(dir, "spec/features/visits_spec.rb"), <<~RUBY)
        RSpec.describe "visits" do
          it "shows an order" do
            order_path(1).upcase
            order_url(1)
            refute order_path(1).nil?
            assert_equal "/orders/1", order_path(1)
            ordr_path(1)
            order_path(1).upcaze
          end
        end
      RUBY
      File.write(File.join(dir, "spec/models/coupon_spec.rb"), <<~RUBY)
        RSpec.describe Coupon do
          it "has a code" do
            refute_nil Coupon.new
            refuse Coupon.new
            order_path(1)
          end
        end
      RUBY
      File.write(File.join(dir, "sig/rspec.rbs"), <<~RBS)
        module RSpec
          def self.describe: (*untyped) ?{ () -> untyped } -> untyped
          def self.configure: () { (untyped) -> untyped } -> untyped
        end
      RBS
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      names = out.lines.grep(%r{\Aspec/}).map { _1[/does not have method `([^`]+)`/, 1] }
      assert_equal %w[order_path ordr_path refuse upcaze], names.compact.sort, [out, err].join("\n---\n")
    end
  end

# A module the boot loaded answers with the first require of a helper,
# as with a gem of the test group that Bundler.require loads.
def test_a_module_the_boot_loaded_answers_with_the_first_require
  Dir.mktmpdir do |dir|
    Shop.copy(dir, database: true)
    File.write(File.join(dir, "config/initializers/matchers.rb"), "require \"rspec/expectations\"\nrequire \"rspec/mocks\"\n")
    File.write(File.join(dir, "spec/rails_helper.rb").tap { FileUtils.mkdir_p(File.dirname(_1)) }, "require \"rspec/rails\"\n")
    status, out, err = Shop.sigfactory(dir, "facts")
    assert_equal 0, status, [out, err].join("\n---\n")
    rows = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))["test_libraries"]
    assert_equal({ "rspec/rails" => %w[RSpec::Matchers RSpec::Mocks::ExampleMethods] },
                 rows.filter_map { [_1["feature"], _1["modules"]] if _1["gem"] == "rspec-rails" }.to_h)
  end
end
  # RSpec's dynamic matchers: a name whose predicate a method holds, an
  # enum value's here, passes on the groups; a misspelled one is refused.
  # The names come from the checked files on each run, so a frozen check
  # reads the decisions that `rbs` kept for them.
  def test_the_dynamic_matchers_of_a_known_predicate_pass
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), File.read(File.join(dir, "Steepfile")).sub(/^(  check .*)$/) { "#{$1}, \"spec\"" })
      FileUtils.mkdir_p(File.join(dir, "spec/models"))
      File.write(File.join(dir, "spec/models/order_spec.rb"), <<~SPEC)
        RSpec.describe Order do
          it "reads the dynamic matchers" do
            order = Order.new
            expect(order).to be_paid
            expect(order).to be_a_pending
            expect(order).to be_shiped
          end
        end
      SPEC
      File.write(File.join(dir, "spec/rails_helper.rb"), "require \"rspec/expectations\"\n")
      File.write(File.join(dir, "sig/rspec.rbs"), <<~RBS)
        module RSpec
          def self.describe: (*untyped) ?{ () -> untyped } -> untyped
        end
      RBS
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      names = out.lines.grep(%r{\Aspec/}).map { _1[/does not have method `([^`]+)`/, 1] }
      assert_equal %w[be_shiped], names, [out, err].join("\n---\n")
      status, out, err = Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
      assert_equal names, out.lines.grep(%r{\Aspec/}).map { _1[/does not have method `([^`]+)`/, 1] }, [status, out, err].join("\n---\n")
    end
  end

  # A class or module the checked code names that answers only once a
  # test helper requires its file goes into the signatures with its
  # methods, as Capybara::DSL does where a helper requires capybara/rails
  # and includes it in a test class. A test library module that no spec
  # group includes stays out.
  def test_a_name_a_helper_require_defines_reaches_the_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      helper = File.join(dir, "test/test_helper.rb")
      File.write(helper, File.read(helper).sub("require \"rails/test_help\"\n", "require \"rails/test_help\"\nrequire \"rspec/expectations\"\n") +
                         "\nmodule ActiveSupport\n  class TestCase\n    include RSpec::Matchers\n  end\nend\n")
      FileUtils.mkdir_p(File.join(dir, "test/models"))
      File.write(File.join(dir, "test/models/matched_test.rb"), <<~TEST)
        require "test_helper"

        class MatchedTest < ActiveSupport::TestCase
          test "matches" do
            expect(regular.name).to eq("aki")
            no_such_helper
          end
        end
      TEST
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      names = out.lines.grep(%r{\Atest/models/matched_test}).map { _1[/does not have method `([^`]+)`/, 1] }
      assert_equal %w[no_such_helper], names, [out, err].join("\n---\n")
      rows = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))["test_libraries"]
      row = rows.find { _1["feature"] == "rspec/expectations" }
      assert_includes row["named"].map { _1.dig("namespace", "name") }, "RSpec::Matchers"
    end
  end
end
