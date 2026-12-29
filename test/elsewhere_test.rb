# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/elsewhere"

# What a file that the checker does not read may call. The calls are run by
# test/probes/unread-templates; here each way to write one is told apart.
class ElsewhereTest < Minitest::Test
  def test_present_takes_a_known_entity_as_a_class
    handlers = ->(text) { Sigfactory::Elsewhere.handlers(Prism.parse(text).value, entities: Set["OrderEntity"]) }
    assert_empty handlers.call("present order, with: OrderEntity")
    ["present order, with: Other", "present order, with: name", "options = { with: OrderEntity }",
     "rescue_from Error, with: OrderEntity", "present order, with: OrderEntity, before_add: name"].each do |text|
      refute_empty handlers.call(text), text
    end
  end

  # A private method that the text does not spell.
  def by_value(text, path = "a.rb") = Sigfactory::Elsewhere.new({ path => text }).reason("other", ["::Shop"], built: false)

  # The initialize of a class that the text does not spell.
  def building(text, path = "a.rb") = Sigfactory::Elsewhere.new({ path => text }).reason("initialize", ["::Shop"], built: true)

  # `proc { }` is no name where a class runs it, and may be one where self may
  # be an object with a method of the name.
  def test_a_proc_under_a_key_that_takes_a_name
    known = Sigfactory::GivenNames::NONE.with(procs: true)
    held = ->(text, by = known) { Sigfactory::GivenNames.knowing(by) { Sigfactory::Elsewhere.handlers(Sigfactory::Trees.of(text).value).size } }
    ["class A\n  rows :b, reject_if: proc { |row| row }\nend\n", "module A\n  OPTIONS = { with: lambda { 1 } }.freeze\nend\n", "class A\n  if late\n    rows :b, reject_if: proc { 1 }\n  end\nend\n"].each do |text|
      assert_equal [0, 1], [held.(text), held.(text, Sigfactory::GivenNames::NONE)], text
    end
    ["rows :b, reject_if: proc { 1 }\n", "class A\n  def b = { with: proc { 1 } }\nend\n", "class A\n  late { rows reject_if: proc { 1 } }\nend\n", "class A\n  class << self\n    rows reject_if: proc { 1 }\n  end\nend\n",
     "class A\n  rows reject_if: proc(&late)\nend\n", "class A\n  rows reject_if: late.proc { 1 }\nend\n", "class A\n  rows reject_if: proc(1) { 1 }\nend\n", "class A\n  rows reject_if: proc { 1 }.call\nend\n", "class A\n  rows reject_if: (late || proc { 1 })\nend\n"].each { assert_equal 1, held.(_1), _1 }
  end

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
    ["a.send(name, 1)", "a.__send__(\"\#{y}\")", "a.method(name)", "a.instance_eval(code)", "eval code", "define_method(name) { 1 }"].each do |code|
      assert_equal "a.rb:1 takes the name of what it calls from a value, and the check does not read that file", by_value(code), code
      assert_equal "a.rb:1 may build any class, and the check does not read that file", building(code), code
      ["<%= #{code} %>", "<% #{code}\n if x %>"].each { |page| refute_nil by_value(page, "a.html.erb"), page }
    end
    ["a.send(:x, 1)", "a.send :x", "a.method", "a.instance_eval { 1 }", "form(method: :post)", "link(x, method: verb)", "eval \"x\""].each do |code|
      assert_nil by_value(code), code
      assert_nil by_value("<%= #{code} %>", "a.html.erb"), code
    end
  end

  def test_a_call_of_a_library_that_sends_a_name
    ["a.enum_for(name, 1)", "send_action(name, 1)", "assert_operator(a, name, 1)", "assert_send([a, name, 1])", "def_delegator(:@a, name, :made)", "RubyVM::InstructionSequence.compile(code).eval"].each do |code|
      assert_equal "a.rb:1 takes the name of what it calls from a value, and the check does not read that file", by_value(code), code
    end
    ["a.enum_for(:each, 1)", "send_action(:index)", "assert_operator(1, :<, count)", "def_delegator(:@a, :size, :made)", "require \"delegate\"", "library \"json\", \"delegate\""].each { assert_nil by_value(_1), _1 }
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
    # Another send of the text has names of its own.
    text = "def any = Rows.send(@way, 1)\n#{text}"
    refute_nil found.(%w[load fill]).reason("other", ["::Shop"], built: false)
  end

  # A shell script runs programs, so its own eval takes no Ruby name.
  def test_a_shell_script_counts_by_its_words
    script = "#!/usr/bin/env bash\neval \"$(mise env)\"\nbin/rails runner 'Badge.new(1)'\n"
    assert_nil by_value(script, "bin/setup")
    refute_nil Sigfactory::Elsewhere.new({ "bin/setup" => script }).reason("initialize", ["::Badge"], built: true)
  end
  def test_a_name_with_letters_outside_ascii_is_a_word
    others = Sigfactory::Elsewhere.new({ "lib/tasks/a.rake" => "größe(:odd)\nself.größe_neu = 1\n" })
    refute_nil others.reason("größe", ["::Shelf"], built: false)
    refute_nil others.reason("größe_neu=", ["::Shelf"], built: false)
    assert_nil others.reason("gr", ["::Shelf"], built: false)
  end

  # Whether a file may build a Badge whose initialize takes two arguments.
  def badge(text, path = "a.rb", **)
    found = Sigfactory::Elsewhere.new({ path => text }, **)
    found.reason("initialize", ["::Badge"], built: true) { |passed| !passed.is_a?(Sigfactory::Elsewhere::Built) || passed.count == 2 && passed.keywords.empty? }
  end

  def test_a_file_holds_a_class_only_where_it_may_build_it
    ["Badge::SIZES.first", "x = 1 # a Badge", "Badge::Deep::SIZES.size", "p \"Object.x(Badge, 'a', { get: () => 1 })\"", "Struct.new(:size).new(1, 2)", "::Struct.new(:size, keyword_init: true).new(1, 2)"].each { assert_nil badge(_1), _1 }
    ["Badge.new(1, 2)", "Shop::Badge.new(1, 2)", "p Badge", "Badge::DEFAULT.new(1, 2)", "use(Badge::DEFAULT)", "Badge::SIZES", "class Low < Badge; end", "p \"Badge\"", "p \"Shop::Badge\"", "p \"\#{x}::Badge\"", "p \"Badge.new(1, 2)\"",
     "p :Badge", "p %w[Badge]", "Badge ||= 1", "Badge, x = 1, 2", "Struct.new(*names).new(1, 2)", "Struct.new(:size) { }.new(1, 2)", "Shop::Struct.new(:size).new(1, 2)"].each { refute_nil badge(_1), _1 }
    refute_nil badge("p= Badge::SIZES.first", "a.slim")
    assert_nil badge("<p>Badge</p><%= title %>", "a.html.erb")
    refute_nil badge("<p><%= Badge.new(1, 2) %></p>", "a.html.erb")
  end

  def test_a_new_on_a_value_builds_what_its_arguments_fit
    ["row.new(1)", "row.new", "row.new(1, 2, 3)", "row.new(1, 2, by: 3)", "row.new(1) { 2 }"].each { assert_nil badge(_1), _1 }
    ["row.new(1, 2)", "row.new(*all)", "row.new(1, **all)", "row.new(1, \"a\" => 2)", "row.new(1, &block)", "def go(...) = row.new(...)", "row.send(:new, 1)", "row.method(:new)", "rows.map(&:new)"].each { refute_nil badge(_1), _1 }
  end

  # A `new` of the app's own may hand initialize two arguments for one.
  def test_a_new_that_the_app_defines_may_pass_anything
    refute_nil badge("row.new(1)", own_new: true)
    ["class Badge2\n  def self.new(x) = super(x, 2)\nend", "class Row\n  class << self\n    def new(x) = super(x, 2)\n  end\nend", "module Makes\n  def new(x) = super(x, 2)\nend", "x.define_singleton_method(:new) { 1 }", "class Row\n  class << self\n    alias new build\n  end\nend", "class Row\n  class_methods do\n    def new(x) = super(x, 2)\n  end\nend"].each do |text|
      assert Sigfactory::Elsewhere.own_new?("a.rb", text), text
      refute_nil badge("#{text}\nrow.new(1)"), text
    end
    ["class RowsController\n  def new = render\nend", "x = :new", "p 'def new'"].each { refute Sigfactory::Elsewhere.own_new?("a.rb", _1), _1 }
  end
  # `"#{setting}?"` calls what ends in a question mark, whatever setting is.
  def test_a_name_with_text_of_its_own_opens_what_starts_and_ends_so
    reason = ->(text, name, built: false) { Sigfactory::Elsewhere.new({ "a.rb" => text }).reason(name, ["::Shop"], built: built) }
    ['a.send("#{x}?")', 'a.public_send(:"#{x}?", 1)', 'a.__send__("#{x}?".to_sym)', 'a.send("is_#{x}_or#{y}?")'].each do |text|
      assert_nil reason.(text, "held"), text
      refute_nil reason.(text, "is_it_or_held?"), text
    end
    refute_nil reason.('a.send("ne#{x}", 1)', "initialize", built: true)
    refute_nil reason.('a.send("init#{x}", 1)', "initialize", built: true)
    assert_nil reason.('a.send("make_#{x}", 1)', "initialize", built: true)
    passed = Sigfactory::Elsewhere.new({ "a.rb" => 'a.send("#{x}?", 1)' })
    assert_nil(passed.reason("held?", ["::Shop"], built: false) { |given| given.count == 2 })
    refute_nil(passed.reason("held?", ["::Shop"], built: false) { |given| given.count == 1 })
    # Each of these may be a method that takes the next name, or code.
    ['a.send("se#{x}", y)', 'a.send("#{x}_send", y)', 'a.send("#{x}d", y)', 'a.send("instance_#{x}", y)', 'a.send("#{x}#{y}", 1)', 'a.send("x_#{y}" + z)', 'a.method("x_#{y}")'].each { refute_nil reason.(_1, "held"), _1 }
  end
  # A constant can hold a class of another name, so a new on it is one on a
  # value, while a new on a class builds that class alone.
  def test_a_constant_that_holds_another_class
    shop = "class Page\nend\n"
    reason = ->(checked, text) { Sigfactory::Elsewhere.new({ "bin/x.rb" => text }, renamed: Sigfactory::Elsewhere.renamed({ "a.rb" => shop + checked, "bin/x.rb" => text })).reason("initialize", ["::Page"], built: true) }
    ["Late = Page", "Late ||= Page", "Shop::Late = Page", "Late, b = Page, 1", "Late = Class.new(Page)", "Object.const_set(:Late, Page)", "Object.const_set(name, Page)", "Object.send(:const_set, :Late, Page)", "def self.const_missing(name) = Page"].each do |checked|
      assert_equal "bin/x.rb:1 may build any class, and the check does not read that file", reason.(checked, "Late.new(1)"), checked
      refute_nil reason.(checked, "class Own < Late\nend\nOwn.new(1)"), checked
    end
    assert_nil reason.("", "stub_const(Late, :SIZE, 1) { Late.new(1) }")
    refute_nil reason.("", "stub_const(Late, name, 1) { Late.new(1) }")
    ["Late = [1].freeze", "Late = 1", "Other = Page", "class Late\nend"].each { |checked| assert_nil reason.(checked, "Late.new(1)"), checked }
  end
  # What can make a private method public lets a call on any object count.
  def test_a_file_that_may_publish_a_method
    ["Shop.send(:public, *names)", "class Module\n  def private(*) = nil\nend", "alias private puts", "Module.define_method(:private) { nil }"].each { |text| refute_nil found_in("#{text}\nshop.held(1)\n"), text }
    ["Shop.send(:public, :other)", "class Module\n  def privates(*) = nil\nend", "alias other puts"].each { |text| assert_nil found_in("#{text}\nshop.held(1)\n"), text }
    refute_nil found_in("`bin/rails runner 'Shop.new.send(:held, 1)'`")
  end

  def found_in(text) = Sigfactory::Elsewhere.new({ "a.rake" => text }).reason("held", ["::Shop"], built: false)
end
