# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# The types of what a booted application holds for all of its code: its
# paths, its environment, and the messages of a model's errors. Each test
# hands Workspace#written_variables small texts and asks whether what the
# texts do takes the type away.
class ApplicationValuesTest < Minitest::Test
  SHIPPED = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activemodel/error_messages", "railties/application_paths", "railties/application_surface", "railties/environment_reader") }
  MEMBERS = Sigfactory::Contracts.expand(SHIPPED, Shop.facts.expansions).flat_map(&:typed)
  ROOT = "Rails::<<self#root"
  ENVIRONMENT = "Rails::<<self#env"
  QUESTION = "ActiveSupport::EnvironmentInquirer#test?"
  LOCAL = "ActiveSupport::EnvironmentInquirer#local?"
  MESSAGES = "ActiveModel::Errors#full_messages"

  # The keys under which the check finds a place that takes the member's
  # type away, or that of a member its bodies call, as Signatures reads them.
  def self.keys(member)
    called = MEMBERS.select { member.by.include?(_1.method_name) }
    [member, *called].flat_map do |each|
      [each.method_name, each.reads, each.reaches, *each.variables, *each.writers, *[each.name, *(each.calls + each.core).map { _1.split("#", 2).last }].map { Sigfactory::Signatures.call_key(each, _1) },
       *each.makes.map { "#{Sigfactory::Contracts.factory(_1)}#new" }].compact
    end
  end

  def withheld?(method, text)
    member = MEMBERS.find { _1.method_name == method } or flunk "no contract types #{method}"
    Dir.mktmpdir do |root|
      files = text.is_a?(Hash) ? text : { "app/models/late.rb" => text }
      files.each do |path, code|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, code)
      end
      places = Sigfactory::Workspace.new(root, contracts: SHIPPED).send(:written_variables, files.keys.grep(%r{\Aapp/.*\.rb\z}), Shop.facts)
      self.class.keys(member).any? { places.key?(_1) }
    end
  end

  def assert_withheld(method, *texts) = assert_empty(texts.reject { withheld?(method, _1) }, "#{method} keeps the type")

  def assert_kept(method, *texts) = assert_empty(texts.select { withheld?(method, _1) }, "#{method} loses the type")

  def test_the_shop_reads_its_paths_and_its_environment
    written = File.read(File.join(Shop::DIR, "sig/sigfactory/rails.rbs"))
    ["root: () -> ::Pathname", "public_path: () -> ::Pathname", "env: () -> ::ActiveSupport::EnvironmentInquirer"].each { assert_includes written, "  def self.#{_1}\n" }
    # A module of the shop answers full_messages ahead of the library.
    assert_match(/def full_messages: .* -> untyped$/, File.read(File.join(Shop::DIR, "sig/sigfactory/active_model/errors.rbs")))
  end

  def test_the_root
    assert_kept(ROOT, "module Later\n  class Application < Rails::Application\n    # Configuration for the application, engines, and railties goes here.\n    config.x = 1\n  end\nend", "module Rails\n  module ConsoleMethods\n    def admin = 1\n  end\nend", "def label = Rails.root.join(\"a\")", "class Late\n  def initialize(root) = @root = root\n  def root = @root\nend", "class Configuration\n  def root = 7\nend\nROOT = Configuration.new.root")
    assert_withheld(ROOT,
                    "Rails.application = Late.new", "Rails.application.config = Late.new", "def swap = Rails.instance_variable_set(:@application, 7)",
                    "def swap = Rails.application.config.instance_variable_set(:@root, 7)", "def swap = Rails.application.config.instance_eval { @root = 7 }",
                    "def swap(config) = config.method(:instance_variable_set).call(:@root, 7)",
                    "def swap(config) = config.define_singleton_method(:root) { 7 }", "def swap(config)\n  def config.root = 7\nend",
                    "def Rails.root = 7", "Rails.singleton_class.send(:define_method, :root) { 7 }", "module Rails\n  def self.root = 7\nend",
                    "Rails::Engine::Configuration.new.root", "Shop::Application::Configuration.new(7).root", "module Rails\n  class Application\n    OWN = Configuration.new(7).root\n  end\nend", "class Late < Rails::Application\n  OWN = Configuration.new(7).root\nend", "module Loud\n  def root = 7\nend\nRails.extend(Loud)",
                    { "config/initializers/root.rb" => "Rails::Engine::Configuration.new.root" })
  end

  def test_the_public_path
    path = "Rails::<<self#public_path"
    assert_kept(path, "def label = Rails.public_path.join(\"a\")", "Rails.application.config.root = \"/tmp\"")
    assert_withheld(path, "Rails.application = Late.new", "def Rails.public_path = 7", "def Pathname.new(_) = 7", "Rails.define_singleton_method(:public_path) { 7 }")
  end

  def test_the_environment
    assert_kept(ENVIRONMENT, "Rails.env = \"preview\"", "def label = Rails.env.staging?", "def options = { env: \"test\", keys: [:env] }", "class Late\n  def self.new(_) = 7\nend", "class Late\n  attr_reader :env\n  def initialize(env) = @env = env\nend")
    assert_withheld(ENVIRONMENT,
                    "def swap = Rails.instance_variable_set(:@_env, 7)", "def swap = Rails.instance_eval { @_env = 7 }", "Rails.method(:instance_variable_set).call(:@_env, 7)",
                    "def Rails.env = 7", "Rails.define_singleton_method(:env) { 7 }", "class << Rails\n  def env = 7\nend",
                    "def (ActiveSupport::EnvironmentInquirer).new(_) = 7", "Rails.env.class.define_singleton_method(:new) { |_| 7 }", "def swap(made)\n  def made.new(_) = 7\nend",
                    "ActiveSupport.send(:remove_const, :EnvironmentInquirer)")
  end

  def test_a_question_about_the_environment
    assert_withheld(QUESTION, "class String\n  def ==(other) = 7\nend")
    assert_withheld(LOCAL, "class String\n  def in?(other) = 7\nend", "class ActiveSupport::StringInquirer\n  def in?(other) = 7\nend", "class Array\n  def include?(other) = 7\nend", "class String\n  def ==(other) = 7\nend")
    assert_kept(LOCAL, "class Order\n  def in?(other) = 7\n  def include?(other) = 7\n  def ==(other) = 7\nend")
    assert_kept(QUESTION, "class Order\n  def ==(other) = 7\nend", "def label = Rails.env.test?", "Rails.env = \"preview\"")
    assert_withheld(QUESTION,
                    "def swap = Rails.env.instance_variable_set(:@test, 7)", "def swap(env) = env.instance_eval { @test = 7 }",
                    "def swap(env)\n  def env.test? = 7\nend", "Rails.env.define_singleton_method(:test?) { 7 }",
                    "class ActiveSupport::EnvironmentInquirer\n  def test? = 7\nend", "ActiveSupport::StringInquirer.prepend(Module.new { def test? = 7 })")
  end

  def test_the_messages_of_the_errors
    assert_kept(MESSAGES, "def label(errors) = errors.full_messages.to_sentence", "def label(errors) = errors.dup.full_messages",
                "class Late\n  def initialize = @errors = 7\nend", "class Late\n  def copy(errors) = errors.objects.replace([])\nend")
    assert_withheld(MESSAGES,
                    "def swap(errors, other) = errors.copy!(other)", "def swap(errors) = errors.instance_variable_set(:@errors, 7)",
                    "def swap(errors) = errors.objects.define_singleton_method(:map) { 7 }", "def swap(errors)\n  objects = errors.objects\n  def objects.map = 7\nend",
                    "def swap(errors) = errors.objects.define_singleton_method(:deep_dup) { 7 }", "def swap(errors)\n  objects = errors.objects\n  def objects.deep_dup = 7\nend",
                    "def swap(errors) = errors.define_singleton_method(:errors) { 7 }", "def swap(errors)\n  def errors.errors = 7\nend",
                    "def swap(errors) = errors.define_singleton_method(:full_messages) { 7 }", "def swap(errors)\n  def errors.full_messages = 7\nend",
                    "class ActiveModel::Errors\n  def full_messages = 7\nend", "class Array\n  def map = 7\nend")
  end

  # Every question a text that reads the environment asks may be one about
  # an environment of the app's own.
  def test_the_questions_of_a_text_that_reads_the_environment
    assert_equal %w[test?], Sigfactory::Outline.environment_questions("Rails.env.test? if story.can_flag?")
    assert_equal %w[preview? staging?], Sigfactory::Outline.environment_questions("env = Rails.env\nenv.staging? || ::Rails.env.preview? || own?")
  end
end
