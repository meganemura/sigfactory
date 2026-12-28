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

  def test_only_a_call_to_erb_with_a_file_read_turns_on_file_compilation
    ["ERB.new(File.binread(path))", "::ERB.new(::File.read(path))"].each do |call|
      assert Sigfactory::InlineTemplates.reads_files?({ "lib/a.rb" => call })
    end
    refute Sigfactory::InlineTemplates.reads_files?({ "lib/a.rb" => 'ERB.new("File.read(path)")' })
    assert_nil Sigfactory::InlineTemplates.compiled("Text only.\n")
    assert_includes Sigfactory::InlineTemplates.compiled("<%= Box.make %>").to_s, "Box.make"
  end

  def test_a_file_read_as_erb_can_call_the_constructor_outside_the_load_path
    Dir.mktmpdir do |dir|
      write = ->(path, text) { File.write(File.join(dir, path).tap { FileUtils.mkdir_p(File.dirname(_1)) }, text) }
      write.("crate.gemspec", 'Gem::Specification.new { |s| s.name = "crate"; s.version = "1"; s.summary = "Invented"; s.authors = ["Nobody"] }')
      write.("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      write.("config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      write.("lib/box.rb", <<~RUBY)
        class Box
          ALL = {}
          def initialize(x)
            @items = [1]
            @x = x
            ALL[x] = self
          end
          def value = @x
          def self.make = new(1)
          def self.all = ALL.values
          def self.render(path) = ERB.new(File.read(path)).result
        end
      RUBY
      # Only the template changes between runs. A comment makes no call.
      check = lambda do |page|
        write.("templates/a.txt", page)
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.read(File.join(dir, "sig/sigfactory/box.rbs"))
      end
      plain = check.('<%# Box.new("s") %>')
      assert_includes plain, "initialize: (::Integer x)"
      assert_includes plain, "@items: ::Array[::Integer]"
      changed = check.('<% Box.all.first.instance_variable_get(:@items).unshift("s") %>')
      refute_includes changed, "@items: ::Array[::Integer]"
      assert_includes changed, "@items: ::Array[untyped]"
      write.("templates/a.txt", "plain")
      write.("tmp/input.erb", "\0<% Box.new('s') %>")
      assert_includes check.("plain"), "initialize: (untyped x)"
      write.("tmp/input.erb", "plain")
      ['Box.method(:new).call("s")', 'Box.send(:new, "s")', 'Box.public_send(:new, "s")', 'Box.new("s")'].each do |call|
        rbs = check.("<% #{call} %>")
        assert_includes rbs, "initialize: (untyped x)", call
        refute_includes rbs, "@x: ::Integer", call
      end
    end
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
