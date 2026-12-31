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
    assert_equal 0, unknown_lookups(source)
    assert_equal 0, unknown_lookups(source.sub("&Box", "&Kitchen::Box"))
    assert_equal 1, unknown_lookups(source.sub("&Box", "&::Box"))
    nested = source.sub("class Box", "module Kitchen; class Box").sub("module Kitchen\n", "end\nmodule Kitchen\n")
    assert_equal 1, unknown_lookups(nested)
    assert_equal 0, unknown_lookups(nested.sub("&Box", "&::Box"))
  end
end
