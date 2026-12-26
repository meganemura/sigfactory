# frozen_string_literal: true

require "test_helper"
require "sigfactory/inline_templates"

# The templates a class writes in its own body, and what the readers of the
# app's code take from them.
class InlineTemplatesTest < Minitest::Test
  def texts(text) = Sigfactory::InlineTemplates.texts({ "a.rb" => text })

  def test_each_string_that_a_template_call_takes
    assert_equal({ "a.rb:2.erb" => "<b><%= amount(1) %></b>\n" }, texts("class Tag\n  erb_template <<~ERB\n    <b><%= amount(1) %></b>\n  ERB\nend\n"))
    assert_equal({ "a.rb:1.slim" => "b = amount" }, texts("slim_template \"b = amount\"\n"))
    assert_equal({ "a.rb:1.erb" => "a  b" }, texts("self.erb_template(\"a \#{size} b\")\n"))
    ["ERB\n", "erb_template(text)\n", "<<~ERB\n  <%= a %>\nERB\n", "template \"a\"\n"].each { |text| assert_empty texts(text), text }
  end

  TAG = <<~RUBY
    class PriceTag
      def self.erb_template(text) = @text = text

      %s

      def cheap = amount(1)
      def self.page = render_with(erb_template(nil))

      private

      def amount(cents) = cents.inspect
    end
  RUBY

  # The heredoc's word closes nothing, and a call in the text counts.
  def test_a_private_method_that_the_template_calls_stays_open
    Shop.require!(self)
    { "erb_template <<~ERB\n    <b><%= title %></b>\n  ERB" => true, "erb_template <<~ERB\n    <b><%= amount(\"1\") %></b>\n  ERB" => false }.each do |template, typed|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, "app/models/price_tag.rb"), format(TAG, template))
        File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        line = File.readlines(File.join(dir, "sig/sigfactory/price_tag.rbs")).grep(/def amount:/).first.to_s
        assert_equal typed, line.include?("(::Integer cents)"), line
      end
    end
  end
end
