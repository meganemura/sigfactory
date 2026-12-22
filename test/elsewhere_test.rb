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

  # A shell script runs programs, so its own eval takes no Ruby name.
  def test_a_shell_script_counts_by_its_words
    script = "#!/usr/bin/env bash\neval \"$(mise env)\"\nbin/rails runner 'Badge.new(1)'\n"
    assert_nil by_value(script, "bin/setup")
    refute_nil Sigfactory::Elsewhere.new({ "bin/setup" => script }).reason("initialize", ["::Badge"], built: true)
  end
end
