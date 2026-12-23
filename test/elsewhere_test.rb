# frozen_string_literal: true

require "test_helper"
require "sigfactory/elsewhere"

# What a file that the checker does not read may call. The calls are run by
# test/probes/unread-templates; here each way to write one is told apart.
class ElsewhereTest < Minitest::Test
  # A private method that the text does not spell.
  def by_value(text, path = "a.rb") = Sigfactory::Elsewhere.new({ path => text }).reason("other", ["::Shop"], built: false)

  # The initialize of a class that the text does not spell.
  def building(text, path = "a.rb") = Sigfactory::Elsewhere.new({ path => text }).reason("initialize", ["::Shop"], built: true)

  def test_a_name_the_text_spells_opens_the_method
    texts = { "config/a.rb" => "Shop::Badge.new(1).send(:scaled, 1)\n", "app/views/_b.html.erb" => "<%= shown(count) %>" }
    found = Sigfactory::Elsewhere.new(texts)
    assert_equal "config/a.rb names it, and the check does not read that file", found.reason("scaled", ["::Badge"], built: false)
    assert_equal "app/views/_b.html.erb names it, and the check does not read that file", found.reason("shown", ["::ShownHelper"], built: false)
    assert_equal "config/a.rb names Badge, and the check does not read that file", found.reason("initialize", ["::Shop::Badge"], built: true)
    assert_equal "config/a.rb names Badge, and the check does not read that file", found.reason("initialize", ["::Star", "::Shop::Badge"], built: true)
    assert_nil found.reason("plain", ["::Badge"], built: false)
    # The name of a writer is no word of the text that calls it.
    assert_equal "a.rb names it, and the check does not read that file", Sigfactory::Elsewhere.new({ "a.rb" => "badge.instance_eval { self.scale = 1 }" }).reason("scale=", ["::Badge"], built: false)
    assert_nil found.reason("initialize", ["::Star"], built: true)
  end

  def test_a_call_that_takes_the_name_from_a_value_opens_every_method
    ["a.send(name, 1)", "a.__send__(\"x\#{y}\")", "a.method(name)", "a.instance_eval(code)", "eval code", "define_method(name) { 1 }"].each do |code|
      assert_equal "a.rb:1 takes the name of what it calls from a value, and the check does not read that file", by_value(code), code
      assert_equal "a.rb:1 may build any class, and the check does not read that file", building(code), code
      ["<%= #{code} %>", "<% #{code}\n if x %>"].each { |page| refute_nil by_value(page, "a.html.erb"), page }
    end
    ["a.send(:x, 1)", "a.send :x", "a.method", "a.instance_eval { 1 }", "form(method: :post)", "link(x, method: verb)", "eval \"x\""].each do |code|
      assert_nil by_value(code), code
      assert_nil by_value("<%= #{code} %>", "a.html.erb"), code
    end
  end

  # The name the text spells is the one of a call that takes another name.
  def test_a_call_by_a_name_that_is_handed_on_opens_every_method
    ["a.public_send(:send, name, 1)", "a.public_send(\"send\", name)", "a.try(:send, name)", "a.method(:send).call(name)", "a.public_send(way, name)", "a.public_method(way)",
      "a.send(:sca.to_s + \"led\", 1)", "[a, name].reduce(:send)", "[a, name].reduce(way)", "[a, name].send(:reduce, way)", "list.each(&:send)", "alias_method :run, :send", "a.send(*names)",
      "way.to_sym.method(:to_proc).call.call(a, name)", "eval \"a.send(b)\""].each do |code|
      refute_nil by_value(code), code
      refute_nil by_value("<p>a page</p>\n<%= #{code} %>", "a.html.erb"), code
    end
    ["a.public_send(:send, :x, 1)", "a.send(:define_method, :x) { 1 }", "[a, 1].reduce(:x)", "[1, 2].reduce(0) { |sum, each| sum + each }", "list.each(&:x)", "alias_method :run, :x",
      "form(method: :post) { |f| f.submit \"send\" }"].each do |code|
      assert_nil by_value(code), code
      assert_nil by_value("<p>send us a letter</p>\n<%= #{code} %>", "a.html.erb"), code
    end
  end

  # A template of another language is read by its words.
  def test_a_text_that_is_no_ruby_counts_by_its_words
    ["= a.send(name)", "= a.public_send(:send, name)", "= a.send(:x.to_s + y)", "= list.map(&:send)", "= a.method(:send).call(name)"].each { |line| refute_nil by_value("p <\n#{line}\n%", "a.slim"), line }
    ["= a.send(:x)", "= a.send :x, 1", "= form(method: :post)", "= yield :head"].each { |line| assert_nil by_value("p <\n#{line}\n%", "a.slim"), line }
  end

  # Text between the tags is no Ruby, and a layout yields.
  def test_a_layout_is_read_as_ruby
    page = "<html>\n<%# a.send(name) %>\n<%= yield :head %>\n<% if a -%>\n  <%= link do %>eval it<% end %>\n<% end %>\n</html>\n"
    assert_nil by_value(page, "a.html.erb")
    assert_equal "a.html.erb:8 takes the name of what it calls from a value, and the check does not read that file", by_value("#{page}<%= a.send(name) %>", "a.html.erb")
  end

  # public_send reaches no private method, and `new` is public.
  def test_a_public_send_reaches_new_alone
    assert_nil by_value("a.public_send(name)")
    refute_nil building("a.public_send(name)")
    assert_nil by_value("<%= a.try name %>", "a.html.erb")
    refute_nil building("<%= a.try name %>", "a.html.erb")
  end

  def test_a_new_on_what_is_no_constant_opens_every_initialize
    ["kind.new(1)", "self.class.new", "a.kind&.new", "kinds.map(&:new)", "kind.public_send(:new, 1)", "kind.method(:new)", "(a ? b : Star).new", "Class.new(kind).new"].each do |code|
      refute_nil building(code), code
      refute_nil building("<%= #{code} %>", "a.html.erb"), code unless code.start_with?("(a", "Class")
    end
    ["Star.new", "Net::HTTP.new", "(a ? Net::HTTP : Star).new(1)", "Class.new.include(Star).new", "Class.new(Star).new", "a.renew"].each { |code| assert_nil building(code), code }
  end

  # GivenNames says which names a local holds where every caller shows them.
  def test_a_send_by_a_name_that_every_caller_shows_counts_by_that_name
    text = "def refused(name, x) = Rows.public_send(name, x)\n"
    found = lambda do |names|
      known = Sigfactory::GivenNames::Known.new(sent: { "a.rb" => [text, { text.index("(name, x)\n") + 1 => names }] }, libraries: Set.new)
      Sigfactory::GivenNames.knowing(known) { Sigfactory::Elsewhere.new({ "a.rb" => text }) }
    end
    assert_nil found.(%w[load fill]).reason("other", ["::Shop"], built: false)
    assert_equal "a.rb names it, and the check does not read that file", found.(%w[load fill]).reason("fill", ["::Shop"], built: false)
    refute_nil found.(%w[load send]).reason("other", ["::Shop"], built: false)
    refute_nil by_value(text)
  end

  # A shell script runs programs, so its own eval takes no Ruby name.
  def test_a_shell_script_counts_by_its_words
    script = "#!/usr/bin/env bash\neval \"$(mise env)\"\nbin/rails runner 'Badge.new(1)'\n"
    assert_nil by_value(script, "bin/setup")
    refute_nil Sigfactory::Elsewhere.new({ "bin/setup" => script }).reason("initialize", ["::Badge"], built: true)
  end

  def test_a_name_with_letters_outside_ascii_is_a_word
    others = Sigfactory::Elsewhere.new({ "lib/tasks/a.rake" => "shelf.größe(:odd)\nshelf.größe_neu = 1\n" })
    refute_nil others.reason("größe", ["::Shelf"], built: false)
    refute_nil others.reason("größe_neu=", ["::Shelf"], built: false)
    assert_nil others.reason("gr", ["::Shelf"], built: false)
  end
end
