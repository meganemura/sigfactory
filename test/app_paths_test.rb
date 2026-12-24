# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/names/app_paths"
require "sigfactory/redefined"

class AppPathsTest < Minitest::Test
  # The file that the argument of the first call in the code names.
  def placed(code, texts = [], path: "test/orders/reset_test.rb")
    tree = Prism.parse(code).value
    names = Sigfactory::AppPaths.defined([tree, *texts.map { Prism.parse(_1).value }])
    Sigfactory::AppPaths.new(path, tree, own: ->(name) { names.include?(name) }).placed(tree.statements.body.first.arguments.arguments.first)
  end

  def test_a_path_that_starts_at_the_folder_of_the_app
    ['Rails.root.join("script/reset")', 'Rails.root.join("script", "reset").to_s', '::Rails.root.join("script").join("reset")', 'Rails.root + "script/reset"', 'Rails.root / "script" / "reset"', 'Rails.root.join("lib") + "../script/reset"', 'File.join(Rails.root, "script/reset")', '"#{Rails.root}/script/reset"',
     'File.expand_path("../../script/reset", __dir__)', 'File.expand_path("../../../script/reset", __FILE__)', 'File.join(File.dirname(__FILE__), "../../script/reset")'].each { assert_equal "script/reset", placed("load #{_1}"), _1 }
  end

  def test_a_path_that_the_text_does_not_settle
    ['Rails.root.join("script", name)', 'Rails.root.join("/etc/reset")', '"script/reset"', 'Rails.root + "/etc/reset"', 'Rails.root + name', 'Rails.root.to_s + "/script/reset"', 'File.join(Rails.root, "script") + "/reset"', "path", 'Rails.root.join("reset").sub("a", "b")', 'File.expand_path("script/reset")', 'File.join("~", "reset")',
     'Engine.root.join("script/reset")'].each { assert_nil placed("load #{_1}"), _1 }
    assert_equal "../reset", placed('load Rails.root.join("../reset")'), "no text of the app has such a path"
  end

  def test_a_text_that_may_give_the_app_another_folder
    ["class << Rails\n  def root = 1\nend", "def Rails.root = 1", "module Rails\nend", "Rails = other", "allow(Rails).to receive(:root)", "Rails.stub(:root, other) { go }", "Rails.define_singleton_method(:root) { other }", "app = Rails",
     "config.root = other", "Rails.application = other", "class Pathname\n  def join(*) = other\nend", "refine(Pathname) { def join = 1 }", "File.extend(Loud)"].each { assert_nil placed('load Rails.root.join("reset").to_s, File', [_1]), _1 unless _1.start_with?("File") }
    ["File.extend(Loud)", "File.stubs(join: 1)", "allow(File).to receive(:join)", "class File\nend", "def File.join(*) = 1", "path.stubs(:join)", "path.stubs(:+)", "allow(path).to receive(:join)", "Paths = File\nallow(Paths).to receive(:join)",
     "allow(Mailer).to receive(:new) { allow(File).to receive(:join) }"].each { assert_nil placed('load File.join(Rails.root, "reset")', [_1]), _1 }
  end

  # Rails.root is read through the configuration of the application, so a
  # text may read a value of one of them or set an option, and nothing more.
  def test_a_text_that_may_give_the_configuration_another_root
    config = "Rails.application.config"
    ["#{config}.stubs(:root).returns(other)", "allow(#{config}).to receive(:root)", "#{config}.define_singleton_method(:root) { other }", "config = #{config}\ndef config.root = other", "#{config}.extend(Moved)", "go(Rails.configuration)",
     "class Rails::Engine::Configuration\n  def root = other\nend", "module Moved\n  def root = other\nend", "#{config}.public_send(:root=, other)", "Rails.application.config = other", "Rails.application.instance_variable_set(:@config, other)",
     "Engine.any_instance.stubs(:config)", "Rails.configuration.tap { |config| go(config) }", "Rails.configuration.tap(&go)", "x = Rails.configuration.tap { |config| config.x = 1 }", "def app = Rails.application", "class << Rails.application\n  def config = other\nend",
     "stub_const(\"::Rails\", Fake)", "Box.const_set(:Pathname, Fake)"].each { assert_nil placed('load Rails.root.join("reset").to_s', [_1]), _1 }
    ["class << File\nend", "stub_const(\"File\", Fake)", "def __dir__ = other", "define_method(:__dir__) { other }"].each { assert_nil placed('load File.expand_path("../reset", __dir__)', [_1]), _1 }
  end

  def test_a_text_that_leaves_the_folder_alone
    ["class Tree\n  def root = 1\nend", "Rails.logger.info(1)", "Rails.logger = other", "Rails.application.routes.draw { go }", "defined?(Rails) && Rails.env.test?", "Rails::VERSION::MAJOR", "allow(File).to receive(:read)", "x.is_a?(File)",
     "allow(Mailer).to receive(:new).with(one).and_return(two)", "expect(Shop::Mailer).to_not receive(:new)", "Mailer.stubs(:join)",
     "run Rails.application", "session = ActionDispatch::Integration::Session.new(Rails.application)", "Rails.application.config.x.limit = 1", "Rails.application.name", "class << Rails.application\n  def domain = 1\nend", "class Shop\n  def config = 1\nend",
     "def go\n  Rails.configuration.tap { |config| config.x.pool = config.x.pool.next }\n  1\nend", "stub_const(\"Shop::LIMIT\", 1)"].each do |code|
      assert_equal "reset", placed('load File.join(Rails.root, "reset")', [code]), code
    end
  end

  # A load of a file of the app is read where the file is. Any other path may
  # be any file.
  def test_a_load_of_a_file_that_is_one_of_the_texts
    computed = lambda do |code, more = {}|
      Sigfactory::Redefined.definitions({ "test/reset_test.rb" => code, "script/reset" => "class Order\n  def title = 1\nend" }.merge(more)).any? { _1.label == Sigfactory::Redefined::COMPUTED_LOAD }
    end
    refute computed.('load Rails.root.join("script/reset").to_s')
    refute computed.('Kernel.load(File.expand_path("../script/reset", __dir__))')
    assert computed.('load Rails.root.join("script/other").to_s'), "no text is that file"
    assert computed.('load Rails.root.join(name).to_s')
    refute computed.('load Rails.root.join("script/reset").to_s, true')
    into = ->(code) { Sigfactory::Redefined.definitions({ "test/reset_test.rb" => code }).map(&:label) }
    ['load Rails.root.join("script/reset").to_s, Late', 'load Rails.root.join("script/reset").to_s, *late', 'load "./script/reset", Late', 'send(:load, "./script/reset", Late)'].each { |code| assert_includes into.(code).map { _1.delete_prefix("send of ") }, "load into a module", code }
    assert computed.('load Rails.root.join("script/reset").to_s', "lib/late.rb" => "def Rails.root = other")
    assert computed.('load File.expand_path("reset", __FILE__)'), "a file run through a link has the path of the link"
  end
end
