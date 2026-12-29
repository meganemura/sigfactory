# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_domains"

class FieldDomainsTest < Minitest::Test
  def shop(rhs, name = "push")
    FieldDomains.new(<<~RUBY)
      class Shop
        def source(flag)
          if flag then [] else {} end
        end
        def set(flag)
          @items = #{rhs}
        end
        def show
          @items.#{name}(1)
        end
      end
    RUBY
  end

  ID = "v:::Shop@items"

  def test_real_union
    model = shop("source(flag)", "key?")
    f, r, both = model.query(ID, :literal)
    assert_equal %w[::Array ::Hash], f
    assert_operator r.size, :>, 1
    assert_equal ["::Hash"], both
    assert_equal both, model.query(ID, :literal, unknown: true).last
    assert_equal f, model.query(ID, :literal, dynamic: true).last
    assert_operator model.query(ID, :union).first.size, :>, 2
  end

  def test_coarsening
    model = shop("[]")
    assert_equal :container_only, model.reason(ID)
    assert_equal ["::Array"], model.query(ID, :coarse).last
    assert_equal ["::Array"], model.query(ID, :literal).first
    assert_empty shop("{}").query(ID, :literal).last
  end

  def test_no_dropped_path
    ["if flag then [] else external end", "@items"].each do |rhs|
      model = shop(rhs)
      assert_operator model.query(ID, :literal, unknown: true).last.size, :>, 1
    end
  end
end
