# frozen_string_literal: true

module MethodLookups
  def test_a_nested_constant_shadows_a_replaced_lookup
    source = <<~RUBY
      class Box
        define_singleton_method(:method) { |key| :upcase }
      end
      module Kitchen
        class Box
          def self.label(x) = x.to_s
        end
        [1].map(&Box.method(:label))
      end
      class Q
        def get = 1
      end
      Q.new.get.upcase
      1.upcase
    RUBY
    assert_raises(NoMethodError) { Module.new.module_eval(source) }
    assert_equal 0, lookup_installations(source)
    assert_equal 0, lookup_installations(source.sub("&Box", "&Kitchen::Box"))
    assert_equal 0, lookup_installations(source.sub("&Box", "&::Box"))
    nested = source.sub("class Box", "module Kitchen; class Box").sub("module Kitchen\n", "end\nmodule Kitchen\n")
    assert_equal 0, lookup_installations(nested)
    assert_equal 0, lookup_installations(nested.sub("&Box", "&::Box"))
  end

  def test_ambiguous_constant_reads_preserve_unrelated_diagnostics
    assert_equal 0, lookup_installations(<<~RUBY)
      class Box; define_singleton_method(:method) { |key| :upcase }; end
      class Parent; class Box; def self.label(x) = x.to_s; end; end; class Kitchen < Parent; [1].map(&Box.method(:label)); end
      class Q; def get = 1; end
      Q.new.get.upcase
      1.upcase
    RUBY
    assert_equal 0, lookup_installations(<<~RUBY)
      class Box; define_singleton_method(:method) { |key| :upcase }; end
      class Item; def self.label(x) = x.to_s; end; module Kitchen; Box = Item; [1].map(&Box.method(:label)); end
      class Q; def get = 1; end
      Q.new.get.upcase
      1.upcase
    RUBY
    assert_equal 0, lookup_installations(<<~RUBY)
      class Box; def self.label(x) = x.to_s; end
      module Kitchen; [1].map(&Box.method(:label)); end
      module Kitchen; class Box; define_singleton_method(:method) { |key| :upcase }; end; end
      class Q; def get = 1; end
      Q.new.get.upcase
      1.upcase
    RUBY
  end

  def test_a_map_cannot_install_a_method_on_an_unrelated_class
    original = "class Box; def self.label(x) = x.to_s; end"
    map = "[1].map(&Box.method(:label))"
    replacement = "class Box; define_singleton_method(:method) { |key| :upcase }; end"
    safe = replacement.sub(":upcase", ":to_s")
    calls = "class Q; def get = 1; end\nQ.new.get.upcase\n1.upcase"
    [[original, map, replacement], [original, safe, map], [original, safe, map.sub("Box", "::Box")]].each do |lines|
      assert_equal 0, lookup_installations((lines + [calls]).join("\n"))
    end
  end

  def test_the_named_method_on_the_other_side_keeps_its_type
    source = <<~RUBY
      class Q; def get = 1; end
      class Box; def self.log(*) = 0; end
      class Box; define_singleton_method(:method) { |key| :define_singleton_method }; end
      Box.method(:log).to_proc.call(Q, :get, proc { "pear" })
      Q.new.get.upcase
      1.upcase
    RUBY
    definitions = Sigfactory::Redefined.definitions({ "lib/box.rb" => source })
    changes = definitions.select { _1.names == ["get"] && !_1.def }
    assert_equal [true], changes.map(&:singleton)
    local = source.sub("Box.method", "action = Box.method").sub(".to_proc.call", ".to_proc; action.call")
    entries = Sigfactory::Redefined.definitions({ "lib/box.rb" => local })
    assert_equal [true], entries.select { _1.names == ["get"] && !_1.def }.map(&:singleton)
    double = source.sub("Box.method", "class Box; define_singleton_method(:method) { |key| :define_method }; end\nBox.method")
    assert_equal 0, lookup_installations(double)
    lines = source.sub(":define_singleton_method", ":define_method").lines
    lines[2], lines[3] = lines[3], lines[2]
    assert_equal 0, lookup_installations(lines.join)
    assert_equal 0, lookup_installations(source.sub(":define_singleton_method", "public_method(key)"))
  end

  def test_registering_a_callback_does_not_replace_the_named_method
    text = <<~RUBY
      class Order
        def total = 1
      end
      class Registry
        @events = []
        EVENTS = %i[register observe]
        EVENTS.each do |event|
          define_singleton_method(event) { |model, field, handler| @events << [event, model, field, handler] }
        end
      end
      callback = Registry.method(:register).to_proc
      callback.call(Order, :total, proc { |value| value.to_s })
      Order.new.total.upcase
      1.upcase
    RUBY
    assert_equal :upcase, assert_raises(NoMethodError) { Module.new.module_eval(text) }.name
    assert_equal 0, lookup_installations(text)
    helper = text.sub(/EVENTS = .*?EVENTS.each/m, "def self.register(*args) = @events << args; def self.events = %i[start stop]; events.each")
    assert_equal 0, lookup_installations(helper)
    direct = text.sub("callback = ", "").sub(/\.to_proc\s+callback\.call/, ".to_proc.call")
    assert_equal 0, lookup_installations(direct)
  end

  def test_a_literal_event_list_and_a_constant_pick_the_same_methods
    ["EVENTS = %i[register observe]; EVENTS", "%i[register observe]"].each do |events|
      source = <<~RUBY
        class Order; def total = 1; end
        class Registry
          #{events}.each { |event| define_singleton_method(event) { |*args| args } }
        end
        Registry.method(:register).to_proc.call(Order, :total, proc { 0 })
        Order.new.total.upcase
        1.upcase
      RUBY
      assert_equal 0, lookup_installations(source)
    end
  end

  def test_the_installer_and_its_body_must_be_available_at_the_lookup
    first = "class Q; def get = 1; end\nclass Box; def self.log(*) = 0; end"
    install = "class Box; define_singleton_method(:method) { |key| :define_method }; end"
    delayed = "class Box; def self.enable; define_singleton_method(:method) { |key| :define_method }; end; end"
    custom = "class Q; def self.define_method(name, body) = (@entries ||= {})[name] = body; end"
    use = 'Box.method(:log).to_proc.call(Q, :get, proc { "pear" })'
    same = use.sub('proc { "pear" }', "Q.instance_method(:get)")
    [[delayed, use, "Box.enable"], [install, custom, use], [install, same]].each do |lines|
      text = [first, *lines, "Q.new.get.upcase", "1.upcase"].join("\n")
      assert_equal :upcase, assert_raises(NoMethodError) { Module.new.module_eval(text) }.name
      assert_equal 0, lookup_installations(text)
    end
    assert_equal 1, lookup_installations([first, install, use].join("\n"))
  end

  def test_a_hook_can_run_after_the_callback_was_obtained
    text = <<~RUBY
      class Order
        def total = 1
      end
      class Registry
        @events = []
        def self.register(*args) = @events << args
        def self.enable
          define_singleton_method(:method) { |key| :define_method }
        end
      end
      callback = Registry.method(:register).to_proc
      callback.call(Order, :total, proc { "pear" })
      Registry.enable
      Order.new.total.upcase
      1.upcase
    RUBY
    early = text.sub("Registry.enable\n", "").sub("callback = ", "Registry.enable\ncallback = ")
    [text, early].each do |source|
      scope = Module.new
      assert_equal :upcase, assert_raises(NoMethodError) { scope.module_eval(source) }.name
      assert_equal(source == text ? 1 : "pear", scope.const_get(:Order).new.total)
    end
    assert_equal 0, lookup_installations(text)
  end

  def test_a_registration_can_precede_the_plugin_or_use_an_extended_installer
    setup = <<~RUBY
      class Order
        def total = 1
      end
      class Registry
        @events = []
        def self.register(*args) = @events << args
      end
    RUBY
    use = <<~RUBY
      callback = Registry.method(:register).to_proc
      callback.call(Order, :total, proc { "pear" })
    RUBY
    calls = "Order.new.total.upcase\n1.upcase\n"
    fields = <<~RUBY
      module Fields
        def define_method(name, body) = (@fields ||= {})[name] = body
      end
      class Order; extend Fields; end
    RUBY
    ["class Registry; define_singleton_method(:method) { |key| :define_method }; end\n",
     "class Registry; def self.pick(key) = :define_method; class << self; alias method pick; end; end\n"].each do |install|
      files = { "lib/orders.rb" => setup + use, "lib/plugin.rb" => install + calls }
      scope = Module.new
      assert_equal :upcase, assert_raises(NoMethodError) { files.each_value { scope.module_eval(_1) } }.name
      assert_equal 1, scope.const_get(:Order).new.total
      refute Sigfactory::Redefined.definitions(files).any? { _1.label == "a proc from a replaced method lookup" }
      combined = setup + install + fields + use + calls
      assert_equal :upcase, assert_raises(NoMethodError) { Module.new.module_eval(combined) }.name
      assert_equal 0, lookup_installations(combined)
      assert_equal 1, lookup_installations(setup + install + use + calls)
    end
  end
end
