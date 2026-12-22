# frozen_string_literal: true

require "test_helper"
require "sigfactory/reader_safety"

class ReaderSafetyTest < Minitest::Test
  def rejected(source, extra = {})
    files = { "app/controller.rb" => source }.merge(extra)
    Sigfactory::ReaderSafety.reason(files, ["@_request"], ["request", "request="], stock_macros: true)
  end

  WRITERS = [
    "singleton_class.alias_method(:make, :attr_writer); make :_request",
    'class_eval "attr_writer :_request"',
    'attr_writer "_req" "uest"',
    'attr_writer "_req" + "uest"',
    'attr_writer :"_re#{X}"',
    "attr_writer(*Names::ALL)"
  ].freeze

  HOOKS = [
    "ActiveSupport.on_load(:action_controller) { LoadedReader = Class.new(self) { attr_writer :_request } }",
    "Rails.application.config.to_prepare { PreparedReader = Class.new(ActionController::Base) { attr_writer :_request } }"
  ].freeze

  def test_writer_forms
    WRITERS.each do |body|
      assert Prism.parse(body).success?, body
      assert rejected(body), body
    end
    HOOKS.each do |hook|
      path = "config/initializers/install.rb"
      assert_includes rejected("nil", path => hook), path
    end
  end

  def test_all_eight_forms_actually_replace_the_library_read
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "config/initializers/install.rb", HOOKS.join("\n"))
      Probe.write(dir, "names.rb", "module Names; ALL = [:_request]; end")
      program = <<~RUBY
        require_relative "config/environment"
        require_relative "names"
        parent = ActionController::Base
        raise if parent.new.respond_to?(:_request=)
        readers = #{WRITERS.inspect}.map do |source|
          klass = Class.new(parent)
          klass.const_set(:X, "quest")
          klass.class_eval(source)
          klass
        end
        (readers + [LoadedReader, PreparedReader]).each do |klass|
          controller = klass.new
          raise if controller.request == 7
          controller._request = 7
          raise unless controller.request == 7
        end
      RUBY
      output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "-e", program, chdir: dir, unsetenv_others: true)
      assert status.success?, output
    end
  end

  def test_computed_dispatch_without_a_literal_writer
    [
      'alias_method(:w, "instance_variable_#{"set"}")',
      'alias_method(:w, :"instance_variable_#{"set"}")',
      'alias_method(:w, %w[instance variable set].join("_"))',
      'public_send(methods.grep(/variable_set/).first, slot, v)'
    ].each do |source|
      assert Prism.parse(source).success?, source
      assert rejected(source), source
    end
  end

  def test_stock_macro_requires_inert_hooks
    assert_nil rejected("attr_writer :other")
    assert rejected("attr_writer :other", "lib/hooks.rb" => "def self.method_added(name); define_method(:request) { 7 }; end")
    assert rejected("attr_writer :_request")
    assert rejected("attr_reader :request")
  end

  def test_an_attribute_can_replace_the_installation_hook_itself
    klass = Class.new
    klass.singleton_class.class_eval("attr_reader :method_added")
    assert_raises(ArgumentError) { klass.class_eval("def label = nil") }
    assert_includes klass.instance_methods(false), :label
    %w[method_added singleton_method_added inherited attr_writer].each do |name|
      assert rejected("attr_reader :#{name}"), name
    end
  end

  def test_a_module_can_lose_its_installation_behavior_without_an_exception
    stock = Module.new do
      module_function
      def label = 7
    end
    changed = Module.new do
      singleton_class.attr_reader :module_function
      module_function
      def label = 7
    end
    assert_equal 7, stock.label
    refute stock.public_method_defined?(:label)
    refute_respond_to changed, :label
    assert changed.public_method_defined?(:label)
    %w[module_function append_features prepend_features extend_object refine].each do |name|
      assert rejected("attr_reader :#{name}"), name
    end
  end

  def test_truth_tests_require_safe_operands_in_the_original_parse
    %w[&& || and or].each do |operator|
      assert_nil rejected("begin; (0 #{operator} nil); end")
      assert rejected("false #{operator} (@_request = 7)")
      assert rejected("(@_request = 7) #{operator} true")
    end
    assert rejected("begin; true; rescue; nil; end")
    assert rejected("begin; true; ensure; nil; end")
    assert rejected("BEGIN { nil }")
    assert rejected("if (/foo/ && true); nil; end")
    assert rejected("if (true..false); nil; end")
    assert rejected("!true")
  end

  def test_implicit_dispatch_and_incomplete_evidence
    assert_nil rejected("x = true; @other = 1 if x")
    assert rejected("case 1; when 1 then true; end")
    assert rejected("@box.write(7)")
    assert rejected("def f = f")
    assert rejected("def f(")
    assert rejected("x = 1; @_request = x")
  end

  def test_stock_macro_must_preserve_dispatch_dependencies
    contracts = Sigfactory::Contracts.shipped
    names = Sigfactory::ReaderSafety.protected_names(contracts.flat_map(&:typed), contracts.flat_map(&:guards), [])
    %w[processed_mailer deliver _prefixes warden].each do |name|
      assert Sigfactory::ReaderSafety.reason({ "lib/a.rb" => "attr_reader :#{name}" }, [], names, stock_macros: true), name
    end
  end

  def test_unchecked_config
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "config/initializers"))
      File.write(File.join(root, "config/initializers/a.rb"), "attr_writer :_request")
      assert_includes Sigfactory::ReaderSafety.check(root, {}, ["@_request"], ["request"]), "config/initializers/a.rb"
    end
  end

  def test_method_added_withdraws_the_generated_reader_across_mode_changes
    saved = ENV.delete("SIGFACTORY_READER_SAFETY")
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/parcels_controller.rb", <<~SRC)
        class ParcelsController < ActionController::Base
          def self.method_added(name)
            define_method(:request) { 7 } if name == :other=
          end
          attr_writer :other
          def show = request
        end
      SRC
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      metal = File.join(dir, "sig/sigfactory/action_controller/metal.rbs")
      [nil, "1", nil].each do |mode|
        ENV["SIGFACTORY_READER_SAFETY"] = mode
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        line = File.readlines(metal).grep(/^  def request:/).fetch(0)
        assert_match(mode ? / -> untyped$/ : / -> ::ActionDispatch::Request$/, line)
      end
    end
  ensure
    ENV["SIGFACTORY_READER_SAFETY"] = saved
  end
end
