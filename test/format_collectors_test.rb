# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# The type of respond_to's block names the class of the object that
# `Collector.new` gives. Each test hands Workspace#written_variables small
# texts that put another class under the name, give `new` another body, or
# answer respond_to first, and asks that the type goes. Code of the same
# look that changes none of these keeps it, and so does a replacement under
# a name that the text computes, which the type takes for granted
# (docs/research/2026-12/22-format-collectors.md).
class FormatCollectorsTest < Minitest::Test
  MADE = Sigfactory::Contracts.shipped.select { _1.name.start_with?("actionpack/format_collectors") }.filter_map do |contract|
    typed = contract.typed.reject { _1.makes.empty? }
    contract.with(typed:, guards: [], answered: []) unless typed.empty?
  end
  FORMATS = "ActionController::MimeResponds"

  # Whether the type goes when the app holds the files. A text is one file
  # of the app's models, unless its path is given. The check reads the Ruby
  # files under app/ and lib/, and knows of the others.
  def withheld?(text)
    files = text.is_a?(Hash) ? text : { "app/models/late.rb" => text }
    Dir.mktmpdir do |root|
      files.each do |path, code|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, code)
      end
      found = Sigfactory::Workspace.new(root, contracts: MADE).send(:written_variables, files.keys.grep(%r{\A(?:app|lib)/.*\.rb\z}), Shop.facts)
      ["ActionController::MimeResponds#respond_to", "ActionController::MimeResponds::Collector::<<self#new"].any? { found.key?(_1) }
    end
  end

  def assert_withheld(*texts) = assert_empty(texts.reject { withheld?(_1) }, "keeps the type")

  def assert_kept(*texts) = assert_empty(texts.select { withheld?(_1) }, "loses the type")

  def test_the_contract_is_shipped
    assert_equal [%w[respond_to]], MADE.map { |contract| contract.typed.map(&:name) }
  end

  def test_another_class_under_the_name
    assert_withheld(
      "def swap = #{FORMATS}.const_set(:Collector, LoudFormats)",
      "def swap = #{FORMATS}.send(:remove_const, :Collector)",
      "def swap = #{FORMATS}.class_eval { remove_const(:Collector) }",
      "def swap = #{FORMATS}.autoload(:Collector, 'loud')",
      "def swap = #{FORMATS}.try(:const_set, 'Collector', LoudFormats)",
      "def swap = stub_const('#{FORMATS}::Collector', LoudFormats) { go }",
      "def swap = pass(#{FORMATS}, :Collector, LoudFormats, &:const_set)",
      "module ActionController\n  module MimeResponds\n    Collector = LoudFormats\n  end\nend",
      "ActiveSupport.on_load(:loud) { #{FORMATS}.const_set(:Collector, LoudFormats) }"
    )
  end

  # The type takes for granted that no code does this.
  def test_a_name_that_is_computed_keeps_the_type
    assert_kept(
      "def swap(name) = #{FORMATS}.const_set(\"Coll\#{name}\", LoudFormats)",
      "def swap = apply('::#{FORMATS}::Collector = ::LoudFormats')",
      "def swap(name) = #{FORMATS}.const_set(name, LoudFormats)",
      "def swap = #{FORMATS}.constants.each { |name| #{FORMATS}.send(:remove_const, name) }",
      "def swap(name) = #{FORMATS}.send(how, name)",
      "def swap(given) = #{FORMATS}.public_send(*given)",
      "def swap(name, code) = #{FORMATS}.public_send(how, name, code)",
      "def swap(name) = #{FORMATS}.method(:const_set).call(name, LoudFormats)",
      "def swap(code) = eval(code)",
      "def swap(code) = #{FORMATS}.class_eval(code)",
      "def swap(code) = #{FORMATS}.send(:class_eval, code)",
      "def swap(code) = RubyVM::InstructionSequence.compile(code).eval",
      { "lib/loud.rb" => "#{FORMATS}.const_set(%w[Coll ector].join, LoudFormats)" },
      { "db/seeds.rb" => "eval(File.read('loud'))" }
    )
  end

  # The app's process may run a file that the check leaves out.
  def test_a_file_outside_the_check
    swap = "#{FORMATS}::Collector = LoudFormats"
    assert_withheld({ "lib/loud.rb" => swap }, { "lib/tasks/loud.rake" => "task(:loud) { #{swap} }" }, { "config/initializers/loud.rb" => swap },
                    { "app/views/a.html.erb" => "<% #{swap} %>" }, { "spec/loud_spec.rb" => "it('swaps') { #{swap} }" })
  end

  def test_another_new
    assert_withheld(
      "def swap = #{FORMATS}::Collector.define_singleton_method(:new) { |*| LoudFormats.allocate }",
      "def (#{FORMATS}::Collector).new(*) = 7",
      "class #{FORMATS}::Collector\n  class << self\n    def new(*) = 7\n  end\nend",
      "def swap(formats) = formats.class.define_singleton_method(:new) { |*| 7 }",
      "KEPT = #{FORMATS}::Collector\ndef KEPT.new(*) = 7",
      "class Object\n  def self.new(*) = 7\nend",
      "def swap = Class.define_method(:new) { |*| 7 }",
      "class Module\n  def new(*) = 7\nend",
      { "app/models/loud.rb" => "module Loud\n  def new(*) = 7\nend", "app/models/late.rb" => "def swap = #{FORMATS}::Collector.extend(Loud)" },
      { "lib/tasks/loud.rake" => "task(:loud) { #{FORMATS}::Collector.define_singleton_method(:new) { |*| 7 } }" }
    )
  end

  def test_another_respond_to
    assert_withheld(
      "def swap(controller) = controller.define_singleton_method(:respond_to) { |*, &b| b.call(7) }",
      "class NotesController < ActionController::Base\n  def swap = send(:define_singleton_method, :respond_to) { |*, &b| b.call(7) }\nend",
      "def swap(controller) = controller.try(:define_singleton_method, :respond_to) { |*, &b| b.call(7) }",
      "module Loud\n  def swap = define_singleton_method(:respond_to) { |*, &b| b.call(7) }\nend",
      { "app/models/loud.rb" => "module Loud\n  def respond_to(*) = yield(7)\nend", "app/models/late.rb" => "def swap(controller) = controller.extend(Loud)" },
      "def swap(controller) = controller.instance_eval('def respond_to(*) = yield(7)')",
      "def swap(controller) = controller.singleton_class.send(:alias_method, :respond_to, :loud)",
      { "app/models/loud.rb" => "module Loud\n  def respond_to(*) = yield(7)\nend", "lib/tasks/loud.rake" => "task(:loud) { ApplicationController.prepend(Loud) }" },
      { "config/initializers/loud.rb" => "Rails.application.config.after_routes_loaded { ApplicationController.define_method(:respond_to) { |*, &b| b.call(7) } }" }
    )
  end

  def test_what_changes_none_of_these_keeps_the_type
    assert_kept(
      "def plain = Billing.const_set(:Rates, PlainRates)", "def plain = Billing.send(:remove_const, :Rates)",
      "module Billing\n  autoload(:Rates, 'billing/rates')\n  Collector = Struct.new(:rows)\n  def self.rows = Collector.new(1).rows\nend",
      "Billing::Collector = Struct.new(:rows)", "def label(coupon) = coupon.try(:code)", "def codes = pass(Coupon.first, &:code)\n\ndef pass(*given) = yield(*given)",
      "def sort(relation, way) = relation.public_send(way)", "def text(a, b) = \"\#{a}\#{b}\"", "def text(a) = \"Collectors of \#{a}\"",
      "def text(value) = ERB::Util.html_escape(value)", "class Checkout\n  def self.new(*) = super\n  def new = 7\nend",
      { "lib/quiet_tree.rb" => "class QuietTree\n  def self.new(*) = super\nend" },
      # The skeleton of the app's class says this one, in front of the gem's.
      "class NotesController < ActionController::Base\n  def respond_to(*) = yield(7)\nend",
      "class NotesController < ActionController::Base\n  def new = @note = Note.new\n  def show = respond_to { |format| format.html }\nend",
      { "bin/lint" => "#!/usr/bin/env ruby\nload Gem.bin_path('lint', 'lint')" },
      { "test/lib/images_test.rb" => "def load(way, path) = Vips::Image.public_send(way, path)" }
    )
  end
end
