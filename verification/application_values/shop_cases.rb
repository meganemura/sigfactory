# frozen_string_literal: true

# A read of Rails.root, Rails.env or a model's error messages, beside code
# that gives it another value in a way no name in the reader's file shows.
# One booted shop a form (`ONLY` picks one, `NAMES=1` lists them).
# [name, code beside the reader, the reader's body, value, other files]
FORMS = [
  ["control: root", "", "Rails.root", "Pathname.new('/app')"],
  ["control: configured root", "", "Rails.application.config.root", "Pathname.new('/app')"],
  ["control: env", "", "Rails.env.test?", "true"],
  ["control: messages", "", "Order.new.errors.full_messages", "[]"],
  ["the class above the configuration's", "", "Rails.application.config.class.superclass.new.root", "nil"],
  ["the class of a library engine's configuration", "", "ActionCable::Engine.config.class.new.root", "nil"],
  ["the class of the configuration, allocate", "", "Rails.application.config.class.allocate.root", "nil"],
  ["an engine under another name", "module Boxes\n  E = Rails::Engine\nend\n", "Boxes::E::Configuration.new(nil).root", "nil", { "app/models/other_reader.rb" => "class OtherReader\nend\n" }],
  ["an engine under another name, two files", "module Boxes\nend\n", "Parts::E::Configuration.new(nil).root", "nil", { "app/models/parts.rb" => "module Parts\n  E = Rails::Engine\nend\n" }],
  ["another application", "", "Class.new(Rails::Application) { def config = Struct.new(:root).new(3) }.instance.config.root", "3"],
  ["config of the app's own class", "", "Rails.root", "3", { "config/environments/test.rb" => :own_config }],
  ["before the application", "", "EARLY", "nil", { "config/boot.rb" => :early }],
  ["the class of the environment, allocate", "", "Rails.env.class.allocate.test?", "nil"],
  ["the class of the environment, local", "", "Rails.env.class.allocate.local?", "nil"],
  ["a stub of env", "class Crate\n  def self.pretend = Rails.stub(:env, 'production') { CrateReader.new.held }\nend\n", "Rails.env", "'production'"],
  ["a stub of env, a question", "class Crate\n  def self.pretend = Rails.stub(:env, 3) { CrateReader.new.held }\nend\n", "Rails.env", "3"],
  ["a stub of env in a test", "", "Rails.env", "'production'", { "test/models/pretend_test.rb" => "require 'test_helper'\nclass PretendTest < ActiveSupport::TestCase\n  test('a') { Rails.stub(:env, 'production') { CrateReader.new.held } }\nend\n" }],
  ["a stub of root in a test", "", "Rails.root", "'/tmp'", { "test/models/pretend_test.rb" => "require 'test_helper'\nclass PretendTest < ActiveSupport::TestCase\n  test('a') { Rails.stub(:root, '/tmp') { CrateReader.new.held } }\nend\n" }],
  ["mocha", "", "Rails.root", "'/tmp'", { "test/models/pretend_test.rb" => "require 'test_helper'\nclass PretendTest < ActiveSupport::TestCase\n  test('a') { Rails.stubs(:root).returns('/tmp'); CrateReader.new.held }\nend\n" }],
  ["rspec", "", "Rails.env", "'production'", { "spec/models/pretend_spec.rb" => "RSpec.describe CrateReader do\n  it { allow(Rails).to receive(:env).and_return('production') }\nend\n" }],
  ["rspec, of root", "", "Rails.root", "'/tmp'", { "spec/models/pretend_spec.rb" => "RSpec.describe CrateReader do\n  before { allow(Rails).to receive_messages(root: '/tmp') }\nend\n" }],
  ["in? of a string", "class String\n  def in?(other) = 3\nend\n", "(Rails.env = 'test'; Rails.env.local?)", "3"],
  ["in? of a string inquirer", "class ActiveSupport::StringInquirer\n  def in?(other) = 3\nend\n", "(Rails.env = 'test'; Rails.env.local?)", "3"],
  ["include? of an array", "class Array\n  def include?(other) = other.to_s == 'test' ? 3 : !index(other).nil?\nend\n", "(Rails.env = 'test'; Rails.env.local?)", "3"],
  ["== of a string inquirer", "class ActiveSupport::StringInquirer\n  def ==(other) = eql?(other) ? 3 : false\nend\n", "(Rails.env = 'test'; Rails.env.test?)", "true"],
  ["== of a string", "class String\n  def ==(other) = eql?(other) ? 3 : false\nend\n", "(Rails.env = 'test'; Rails.env.test?)", "3"],
  ["expand_path of a pathname", "class Pathname\n  def expand_path(...) = 3\nend\n", "(Rails.application.config.root = '/tmp'; Rails.root)", "3"],
  ["realpath of a file", "class File\n  def self.realpath(...) = '/tmp'\nend\n", "Rails.root", "Pathname.new('/tmp')"],
  ["new of the environment's class", "", "(Rails.env.class.define_singleton_method(:new) { |_| 3 }; Rails.env = 'x'; Rails.env)", "3"],
  ["a method on the environment's class", "", "(Rails.env.class.define_method(:test?) { 3 }; Rails.env.test?)", "3"],
  ["a method on the configuration's class", "", "(Rails.application.config.class.define_method(:root) { 3 }; Rails.root)", "3"],
  ["a frozen copy", "", "Rails.env.dup.tap { |e| e.remove_instance_variable(:@test) }.test?", "nil"],
  ["new of the pathname's class", "", "(Rails.root.class.define_singleton_method(:new) { |_| 3 }; Rails.public_path)", "3"],
  ["a question under another body", "", "(Rails.env.class.alias_method(:test?, :size); Rails.env.test?)", "4"],
  ["messages under another body", "class ActiveModel::Errors\n  alias full_messages size\nend\n", "Order.new.errors.full_messages", "0"],
  ["messages under another body, no class named", "", "(Order.new.errors.class.alias_method(:full_messages, :size); Order.new.errors.full_messages)", "0"],
  ["messages by a delegate", "class ActiveModel::Errors\n  delegate :full_messages, to: :@base\nend\n", "Crate.new.errors.full_messages", "3", { "app/models/crate.rb" => "class Crate\n  include ActiveModel::Validations\n  def full_messages = 3\nend\n" }],
  ["deep_dup of an array", "class Array\n  def deep_dup = {}\nend\n", "Order.new.errors.dup.full_messages", "[]"],
  ["the inner list with a method", "", "Order.new.errors.tap { |e| e.objects.define_singleton_method(:map) { |*| :none } }.full_messages", ":none"],
  ["the inner list with a module", "module Mapped\n  def map(...) = 3\nend\n", "Order.new.errors.tap { |e| e.errors.extend(Mapped) }.full_messages", "3"],
  ["errors by a form's own def", "", "Crate.new.errors.full_messages", "3", { "app/models/crate.rb" => "class Crate\n  include ActiveModel::Validations\n  def errors = Struct.new(:full_messages).new(3)\nend\n" }],
  ["errors made by a subclass", "", "Crate.new.errors.full_messages", "3", { "app/models/crate.rb" => "class Crate\n  include ActiveModel::Validations\n  class List < ActiveModel::Errors\n    def full_messages = 3\n  end\n  def errors = @errors ||= List.new(self)\nend\n" }],
  ["errors that a delegate gives", "", "Crate.new.errors.full_messages", "3", { "app/models/crate.rb" => "class Crate\n  include ActiveModel::Validations\n  delegate :errors, to: :inner\n  def inner = Struct.new(:errors).new(Struct.new(:full_messages).new(3))\nend\n" }]
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
WHOLE = {
  own_config: "Rails.application.class.class_eval { def config = @own ||= super.dup.tap { |c| def c.root = 3 } }\nRails.application.configure { config.eager_load = false }\n",
  early: "ENV['BUNDLE_GEMFILE'] ||= File.expand_path('../Gemfile', __dir__)\nrequire 'bundler/setup'\nrequire 'rails'\nEARLY = Rails.root\n"
}.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
  "app/models/crate.rb" => FORM[1].start_with?("class Crate") ? FORM[1] : "class Crate\nend\n",
  "config/initializers/crate.rb" => FORM[1].match?(/\Aclass (?!Crate)/) ? FORM[1] : "",
  "app/models/#{FORM[1][/\Amodule (\w+)/, 1]&.downcase || 'nothing'}.rb" => FORM[1].start_with?("module") ? FORM[1] : "class Nothing\nend\n",
  "app/models/crate_reader.rb" => "class CrateReader\n  def held = #{FORM[2]}\nend\n",
  **(FORM[4] || {}).transform_values { WHOLE.fetch(_1, _1) }
} }.freeze
CASES = [[FORM[0], nil, FORM[3], "CrateReader#held"]].freeze
