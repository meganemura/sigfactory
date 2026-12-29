# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbs"
require "tmpdir"

class TableClosureGuardsTest < Minitest::Test
  WRITER = File.join(__dir__, "measure.rb")
  ROOT = File.expand_path("../../..", __dir__)

  def test_safe_writer_can_return_nil_without_evaluating_the_assignment
    rows = candidates(<<~RUBY)
      class Shop
        attr_accessor :price
        def set(item)
          item&.price = 7
        end
      end
    RUBY
    rows.each_value { |types| refute_includes types, "Shop#set" }
  end

  def test_data_section_cannot_hide_a_later_file
    measure("class Shop\n  def total = 'tea'\nend\n__END__\n",
            "class Shop\n  def total = 7\nend\n") do |status, files, log|
      refute status.success?, log
      assert_empty files
    end
  end

  def test_an_unrelated_price_cannot_type_an_unset_reader
    rows = candidates(<<~RUBY)
      class Shop
        class Item
          def price = 7
        end
        attr_accessor :price
        def total = price
      end
    RUBY
    rows.each_value do |types|
      assert_equal "::Integer", types["Shop::Item#price"]
      refute_includes types, "Shop#total"
    end
  end

  def test_private_definition_replaces_the_literal_body
    rows = candidates(<<~RUBY)
      class Shop
        def value = 7
        private def value = "tea"
      end
    RUBY
    rows.each_value { |types| refute_includes types, "Shop#value" }
  end

  def test_an_implicit_call_to_the_checked_method_needs_the_dispatch_switch
    rows = candidates(<<~RUBY)
      class Shop
        def price = 7
        def total = price
      end
    RUBY
    rows.each do |file, types|
      assert_equal "::Integer", types["Shop#price"]
      if file.end_with?("-true.rbs")
        assert_equal "::Integer", types["Shop#total"]
      else
        refute_includes types, "Shop#total"
      end
    end
  end

  private

  def measure(*sources)
    Dir.mktmpdir do |dir|
      shop = File.join(dir, "shop")
      app = File.join(shop, "app")
      out = File.join(dir, "out")
      Dir.mkdir(shop)
      Dir.mkdir(app)
      sources.each_with_index { |src, i| File.write(File.join(app, "shop_#{i}.rb"), src) }
      log, status = Open3.capture2e(RbConfig.ruby, "-W0", "-Ilib", WRITER, out, shop, chdir: ROOT)
      yield status, Dir.glob(File.join(out, "shop-*.rbs")), log
    end
  end

  def candidates(source)
    measure(source) do |status, files, log|
      assert status.success?, log
      assert_equal 16, files.size
      files.to_h do |file|
        types = {}
        RBS::Parser.parse_signature(File.read(file)).last.each do |decl|
          decl.members.each do |member|
            types["#{decl.name}##{member.name}"] = member.overloads.fetch(0).method_type.type.return_type.to_s
          end
        end
        [file, types]
      end
    end
  end
end
