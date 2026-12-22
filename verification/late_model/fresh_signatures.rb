# frozen_string_literal: true

# Run with bundle exec ruby -Itest PATH from the checkout under test.
# Compare the command with the fixture without reusing existing output.
require "test_helper"

class ShopCommandOutput < Minitest::Test
  def files(root)
    folder = File.join(root, "sig/sigfactory")
    Dir.glob("**/*.rbs", base: folder).sort.to_h { |path| [path, File.binread(File.join(folder, path))] }
  end

  def test_fresh_output
    Dir.mktmpdir do |dir|
      root = File.join(dir, "shop")
      FileUtils.mkdir_p(root)
      Shop.copy(root, database: true)
      expected = files(Shop::DIR)
      refute_empty expected
      FileUtils.mv(File.join(root, "sig/sigfactory"), File.join(dir, "original"))
      assert_empty files(root)
      status, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + err
      actual = files(root)
      puts "#{actual.size} generated files"
      assert_equal expected.keys, actual.keys
      assert_empty expected.keys.reject { |path| expected[path] == actual[path] }
    end
  end
end
