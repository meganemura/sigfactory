# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/file_templates"
require "sigfactory/redefined"

# A template of a file of the app runs what the file says, so the readers of
# what the app may replace need not take it for any code.
class FileTemplatesTest < Minitest::Test
  FILES = {
    "config/shop.yml" => "name: <%= ENV.fetch(\"NAME\", \"shop\") %>\n<% %w[a b].each do |word| %>\n<%= word %>: 1\n<% end %>\n",
    "app/views/label.erb" => "<b><%= title %></b>\n",
    "app/views/total.erb" => "<% sum = 0 %><%= sum %>\n"
  }.freeze

  # Each gives a string and runs nothing that a reader asks for.
  QUIET = [
    "ERB.new(File.read(\"config/shop.yml\")).result", "::ERB.new(::File.read(\"./config/shop.yml\")).result", "ERB.new(IO.read(\"config/shop.yml\"), trim_mode: \"-\").result",
    "ERB.new(Rails.root.join(\"config/shop.yml\").read).result", "ERB.new(File.read(Rails.root.join(\"config\", \"shop.yml\"), encoding: \"UTF-8\")).result",
    "erb = ERB.new(File.read(\"config/shop.yml\")); erb.result", "path = \"config/shop.yml\"; ERB.new(File.read(path)).result", "text = File.read(\"config/shop.yml\"); ERB.new(text).result",
    "path = \"config/shop.yml\"; ERB.new(File.read(path)).result if File.exist?(path)", "path = Rails.root.join(\"config/shop.yml\"); ERB.new(path.read).result", "ERB.new(File.read(\"config/env/../shop.yml\")).result",
    "ERB.new(LABEL.read).result(binding)", "ERB.new(LABEL.read).result_with_hash(title: name)", "ERB.new(File.read(\"config/other.yml\")).result", "ERB.new(File.read(\"app/views/total.erb\")).result",
    "YAML.safe_load(ERB.new(Rails.root.join(\"config/shop.yml\").read).result, aliases: true)"
  ].freeze

  # Each may run a code that no text shows, or leaves something behind.
  LOUD = [
    "ERB.new(text).result", "ERB.new(File.read(path)).result", "ERB.new(File.read(\"config/\#{name}.yml\")).result", "ERB.new(File.read(\"/etc/shop.yml\")).result",
    "ERB.new(File.read(\"../shop.yml\")).result", "ERB.new(File.read(\"lib/shop.txt\")).result", "ERB.new(File.read(\"tmp/shop.yml\")).result", "ERB.new(params[:label]).result",
    "path = \"config/shop.yml\"; path << \".erb\"; ERB.new(File.read(path)).result", "path = \"config/shop.yml\"; path.replace(name) if name; ERB.new(File.read(path)).result", "path = \"config/shop.yml\"; keep(path); ERB.new(File.read(path)).result",
    "text = File.read(\"config/shop.yml\"); text.gsub!(\"a\", name); ERB.new(text).result", "text = File.read(\"config/shop.yml\"); all << text; ERB.new(text).result", "ERB.new(File.read(\"config/../tmp/shop.yml\")).result", "ERB.new(File.read(\"config/../../shop.yml\")).result",
    "ERB.new(File.read(\"config/shop.yml\").sub(\"a\", name)).result", "ERB.new(File.read(\"config/shop.yml\") + text).result", "path = \"config/shop.yml\"; path = name; ERB.new(File.read(path)).result",
    "erb = ERB.new(File.read(\"config/shop.yml\")); erb.src << name; erb.result", "erb = ERB.new(File.read(\"config/shop.yml\")); keep(erb); erb.result", "erb = ERB.new(name); erb.result",
    "ERB.new(File.read(\"config/shop.yml\"), trim_mode: \"%\").result", "ERB.new(File.read(\"config/shop.yml\"), **options).result", "ERB.new(File.read(\"app/views/total.erb\")).result(binding)",
    "ERB.new(Finder.read(\"config/shop.yml\")).result", "ERB.new(OTHER.read).result", "ERB.new(File.read(\"config/shop.yml\") { name }).result"
  ].freeze

  # What a tag may hold that a reader asks for.
  TAGS = [
    "def Order.total = 1", "Order.define_method(:total) { 1 }", "Order.class_eval(\"def total = 1\")", "class Order; end", "@total = 1", "$total = 1", "TOTAL = 1", "send(name, 1)",
    "Order.include(Loud)", "Order.alias_method(:total, :size)", "eval(name)", "order.total = 1", "order[:total] = 1", "order.total ||= 1", "load(name)", "orders.each(&name)", "`\#{name}`",
    "yield", "Order.instance_exec { }", "order.method(name).call", "undef total", "alias total size", "ERB.new(name).result"
  ].freeze

  def plain(line, files = FILES, *others)
    texts = files.merge("lib/a.rb" => "LABEL = Rails.root.join(\"app/views/label.erb\")\nOTHER = 1\ndef go(name, options)\n  #{line}\nend\n", **others.each_with_index.to_h { |text, at| ["lib/b#{at}.rb", text] })
    Sigfactory::FileTemplates.new(texts).plain(texts)
  end

  def quiet?(...)
    texts = plain(...)
    refute_includes [0, 3], texts.fetch("lib/a.rb").scan(/^/).size
    !texts.fetch("lib/a.rb").match?(/\bERB\b/)
  end

  def test_a_template_of_a_file_that_holds_no_change_is_a_string
    QUIET.each { |line| assert quiet?(line), line }
    LOUD.each { |line| refute quiet?(line), line }
  end

  def test_a_tag_that_changes_something_keeps_the_template
    TAGS.each { |code| refute quiet?(QUIET.first, FILES.merge("config/shop.yml" => "a: <% #{code} %>\n")), code }
    refute quiet?(QUIET.first, FILES.merge("config/shop.yml" => "a: <% if %>\n")), "code that does not parse"
    assert quiet?(QUIET.first, FILES.merge("config/shop.yml" => "a: <%# def Order.total = 1 %><%% def total %>\n")), "a comment and an escape"
  end

  # A template that runs another one, of the app or of a gem that lies in it.
  NESTED = {
    "config/shop.yml" => "<%\n  path = if Shop.hosted?\n    folder = Gem::Specification.find_by_name(\"shop-extras\").gem_dir\n    File.join(folder, \"config\", \"shop.yml\")\n  else\n    File.join(__dir__, \"shop.own.yml\")\n  end\n%>\n<%= ERB.new(File.read(path)).result %>\n",
    "config/shop.own.yml" => "name: <%= ENV[\"NAME\"] %>\n",
    "extras/config/shop.yml" => "<% stage = Rails.env %>\nname: <%= stage %>\n",
    "extras/shop-extras.gemspec" => "Gem::Specification.new { |spec| spec.name = \"shop-extras\" }\n"
  }.freeze

  def test_a_template_that_runs_another_is_read_with_it
    assert quiet?(QUIET.first, NESTED)
    ["config/shop.own.yml", "extras/config/shop.yml"].each { |path| refute quiet?(QUIET.first, NESTED.merge(path => "a: <% def Order.total = 1 %>\n")), path }
    # With no name for the template, `__dir__` is where the process runs.
    refute quiet?(QUIET.first, NESTED.merge("shop.own.yml" => "a: <% def Order.total = 1 %>\n"))
    refute quiet?(QUIET.first, NESTED.except("extras/shop-extras.gemspec")), "a gem of another place"
    refute quiet?(QUIET.first, NESTED.merge("old/shop-extras.gemspec" => "")), "two of the name"
    refute quiet?(QUIET.first, NESTED, "module Gem\nend\n"), "a Gem of the app"
    { "File.join(__dir__" => "File.join(name", "\"shop-extras\"" => "name", "  else\n    File.join(__dir__, \"shop.own.yml\")\n" => "", "File.read(path)" => "File.read(path + name)", "shop.own.yml" => "shop.yml" }.each do |from, to|
      text = NESTED.fetch("config/shop.yml")
      refute quiet?(QUIET.first, NESTED.merge("config/shop.yml" => text.sub(from, to).tap { refute_equal text, _1 })), to
    end
  end

  def test_a_local_beside_a_constant_is_not_the_constants
    files = FILES.merge("lib/kept.rb" => "at = name\nKEPT = Rails.root.join(\"config\", at)\n")
    refute quiet?("at = \"shop.yml\"; ERB.new(File.read(KEPT)).result", files)
    assert quiet?("at = \"shop.yml\"; ERB.new(File.read(Rails.root.join(\"config\", at))).result", files)
  end

  def test_a_file_class_of_the_app_reads_what_it_likes
    ["def File.read(path) = path", "File.singleton_class.prepend(Loud)", "class ERB\n  def initialize(text) = super(text.upcase)\nend", "File = Finder"].each { |text| refute quiet?(QUIET.first, FILES, text), text }
    line = QUIET.find { _1.include?("IO.read") }
    ["def IO.read(path) = path", "IO.define_singleton_method(:read) { 1 }", "IO.singleton_class.prepend(Loud)"].each { |text| refute quiet?(line, FILES, text), text }
    line = QUIET.find { _1.include?("LABEL") }
    ["LABEL = 1", "Object.const_set(:LABEL, name)", "Shop::LABEL ||= name"].each { |text| refute quiet?(line, FILES, text), text }
  end

  def test_the_words_stand_where_they_did
    text = plain("ERB.new(File.read(\"config/shop.yml\")).result(binding)").fetch("lib/a.rb").lines[3]
    assert_equal "   String(File.read(\"config/shop.yml\")).  to_s(binding)\n", text
  end

  def test_the_readers_of_definitions_find_none
    texts = { "lib/order.rb" => "class Order\n  def title = 1\nend\n" }
    find = ->(line) { Sigfactory::Redefined.places(plain(line).merge(texts)).keys.map(&:first) }
    assert_empty find.(QUIET.first)
    assert_equal ["lib/a.rb", "lib/order.rb"], find.(LOUD.first).uniq.sort
  end
end
