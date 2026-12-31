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
end
