# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# A helper that only hands a value to an element of Action View's tag
# builder, as an attribute, takes any value. The shop boots with a helper
# of each form, and with code that may put another builder in place.
class TagElementsShopTest < Minitest::Test
  BADGES = <<~RUBY
    module BadgeHelper
      def badge(**options) = tag.span("New", **options)

      def rule(**options) = tag.hr(**options)

      def titled(title) = tag.div(title: title)

      def custom(**options) = tag.price_list(**options)

      # The content is no attribute, and content_tag has no row.
      def body(text) = tag.div(text)

      def written(**options) = content_tag(:p, "New", **options)

      # The name comes from the caller.
      def any(name, **options) = tag.public_send(name, **options)

      # The builder's own methods are no element.
      def told(options) = tag.attributes(options)
    end
  RUBY
  TAKES = { "badge" => "**::Sigfactory::_Needs_to_s options", "rule" => "**::Sigfactory::_Needs_to_s options", "titled" => "::Sigfactory::_Needs_to_s title", "custom" => "**::Sigfactory::_Needs_to_s options" }.freeze

  def test_a_value_that_becomes_an_attribute
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/helpers/badge_helper.rb", BADGES)
      # A module that views mix in has a view as self.
      Probe.write(dir, "app/mailers/badge_mailer.rb", "class BadgeMailer < ActionMailer::Base\n  helper BadgeHelper\nend\n")
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      assert_equal TAKES, taken(dir)

      # The view's own safe_join writes a list, so another one may ask more.
      Probe.write(dir, "app/helpers/joined_helper.rb", "module JoinedHelper\n  def safe_join(list, sep = nil) = list.map(&:name).join(sep).html_safe\nend\n")
      assert_empty taken(dir)
      File.delete(File.join(dir, "app/helpers/joined_helper.rb"))

      # So may an element that code gives the builder.
      Probe.write(dir, "app/helpers/joined_helper.rb", "module JoinedHelper\n  def self.open(view) = view.tag.singleton_class.superclass.name == \"ActionView::Helpers::TagHelper::TagBuilder\"\nend\n")
      assert_empty taken(dir)
    end
  end

  # The parameters of the helpers that have an interface.
  def taken(dir)
    kept = ENV.fetch("SIGFACTORY_INTERFACES", nil)
    ENV["SIGFACTORY_INTERFACES"] = "1"
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    File.read(File.join(dir, "sig/sigfactory/badge_helper.rbs")).scan(/def (\w+): \((.*?)\) \?\{/).to_h.select { _2.include?("_Needs_") || _2.include?("top") }
  ensure
    ENV["SIGFACTORY_INTERFACES"] = kept
  end
end
