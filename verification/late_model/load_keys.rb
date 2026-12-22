# frozen_string_literal: true

# Diagnostic for the file-set approach to invalidation. Run with bundle exec ruby -Itest PATH.
# If a loader instead causes unconditional withdrawal, use load_edit.rb to check safety.
require "test_helper"
class LoadKeys < Minitest::Test
  def test_keys
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/installer.rb"
      target = "tmp/generated/special_count.rb"
      ["require_relative \"../../tmp/generated/special_count\"", 'Dir[Rails.root.join("tmp/generated/*.rb")].each { |file| require file }'].each do |stmt|
        Probe.write(root, path, "class Installer; def self.run; #{stmt}; end; end")
        facts = Shop.facts
        keys = [false, true, false].map do |active|
          if active
            Probe.write(root, target, 'GiftCoupon.define_singleton_method(:count) { "local" }')
          else
            FileUtils.rm_f(File.join(root, target))
          end
          ws = Sigfactory::Workspace.new(root)
          [ws.send(:other_texts, [path]).key?(target), ws.send(:results_key, facts, [path])]
        end
        p [stmt, keys.map(&:first), keys.map { _1.last[0, 10] }]
        assert_equal keys.first, keys.last
        refute_equal keys[0].last, keys[1].last
      end
    end
  end
end
