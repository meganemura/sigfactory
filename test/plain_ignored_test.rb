# frozen_string_literal: true

require "test_helper"

# A file of a gem that its Steepfile ignores is loaded with the checked ones,
# so what it does to them counts as it would in a checked file.
class PlainIgnoredTest < Minitest::Test
  COUNT = "class Shop\n  def total = count\n\n  def count = 1\nend\n"
  LOCAL = "class Shop\n  def total\n    n = 1\n    Till.run { n.to_s }\n    n\n  end\nend\n"
  VARIABLE = "class Shop\n  def initialize = @n = 1\n\n  def total = @n\nend\n"
  ARGUMENT = "class Shop\n  def run = total(1)\n\n  private\n\n  def total(n) = n\nend\n"

  def test_an_ignored_file_that_changes_a_checked_one_takes_its_type
    {
      "class Shop\n  def count = 'one'\nend\n" => COUNT,
      "%w[cou].each { |name| Shop.define_method(name + 'nt') { 'one' } }\n" => COUNT,
      "class Till\n  def self.run(&block) = block.binding.local_variable_set(:n, 'one')\nend\n" => LOCAL,
      "class Till\n  def run(shop) = shop.instance_variable_set(:@n, 'one')\nend\n" => VARIABLE,
      "class Till\n  def run(shop) = shop.send(:total, 'one')\nend\n" => ARGUMENT
    }.each do |ignored, checked|
      # `total(n) = n` gives what it is handed, whoever hands it.
      expected = checked == ARGUMENT ? "Value" : nil
      assert_equal [expected], [total(checked, "lib/helper.rb" => ignored)], ignored
    end
  end

  # Tests and examples run apart from what a user of the gem loads.
  def test_what_changes_nothing_or_runs_apart_leaves_the_type
    reopened = "class Shop\n  def count = 'one'\nend\n"
    assert_equal "::Integer", total(COUNT, "lib/helper.rb" => "class Till\n  def run = 2\nend\n")
    assert_equal "::Integer", total(COUNT, "test/shop_test.rb" => reopened, "examples/shop.rb" => reopened)
  end

  # The kept decisions stand only while the ignored file says the same.
  def test_a_change_of_an_ignored_file_decides_again
    Dir.mktmpdir do |root|
      assert_equal "::Integer", total(COUNT, { "lib/helper.rb" => "class Till\nend\n" }, root)
      assert_nil total(COUNT, { "lib/helper.rb" => "class Shop\n  def count = 'one'\nend\n" }, root)
    end
  end

  def test_a_private_identity_method_can_receive_a_value_from_a_loaded_extension
    source = ARGUMENT + "load 'vendor/cache/kit/lib/price.rb'\n"
    side = { "vendor/cache/kit/lib/price.rb" => "class Shop; def extra = total('other'); end" }
    assert_equal "Value", total(source, side)
  end

  private

  # The type decided for Shop#total, nil where it stays untyped.
  def total(checked, others, root = nil)
    return Dir.mktmpdir { total(checked, others, _1) } unless root

    steepfile = "target :lib do\n  signature \"sig\"\n  check \"lib\"\n  ignore \"lib/helper.rb\"\nend\n"
    files = { "shop.gemspec" => "Gem::Specification.new { |s| s.name = 'shop' }\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
              "Steepfile" => steepfile, "lib/shop.rb" => checked, **others }
    files.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), text)
    end
    status, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, err
    JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods").find { _1["name"] == "total" }.fetch("type")
  end
end
