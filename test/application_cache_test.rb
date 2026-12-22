# frozen_string_literal: true

require "test_helper"

class ApplicationCacheTest < Minitest::Test
  def test_cache_reader_needs_a_booted_store_and_no_writer
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "sig/sigfactory/rails.rbs")
      probe = "app/models/cache_probe.rb"
      Probe.write(dir, probe, "class CacheProbe\n  def cached = Rails.cache.read('key')\nend\n")
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.readlines(path, chomp: true).grep(/^  def self.cache:/)
      end
      assert_equal ["  def self.cache: () -> ::ActiveSupport::Cache::Store"], read.call
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", probe)
      assert_equal 0, status, out + err
      Probe.write(dir, "app/models/cache_write.rb", "class CacheWrite\n  def change = Rails.cache = 7\nend\n")
      untyped = ["  def self.cache: () ?{ (untyped) -> untyped } -> untyped"]
      assert_equal untyped, read.call
      Probe.write(dir, "app/models/cache_write.rb", "# no application writer\n")
      Probe.write(dir, "config/initializers/replace_cache.rb", <<~SRC)
        class CustomCache
          def self.supports_cache_versioning? = true
          def read(key) = nil
        end
        Rails.cache = CustomCache.new
      SRC
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      assert_equal untyped, read.call
    end
  end
end
