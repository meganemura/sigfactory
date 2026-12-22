# frozen_string_literal: true

require "test_helper"
require "sigfactory/reader_safety"

class ReaderSafetyTest < Minitest::Test
  def rejected(source, extra = {})
    files = { "app/controller.rb" => source }.merge(extra)
    Sigfactory::ReaderSafety.reason(files, ["@_request"], ["request", "request="], stock_macros: true)
  end

  def test_writer_forms
    [
      "alias make attr_writer; make :_request",
      'class_eval "attr_writer :_request"',
      'attr_writer "_req" "uest"',
      'attr_writer "_req" + "uest"',
      'attr_writer :"_re#{X}"',
      "attr_writer(*Names::ALL)"
    ].each { |body| assert rejected(body), body }
    %w[ActiveSupport.on_load(:action_controller) Rails.application.config.to_prepare].each do |hook|
      path = "config/initializers/install.rb"
      assert_includes rejected("nil", path => "#{hook} { attr_writer :_request }"), path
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
end
