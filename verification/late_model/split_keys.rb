# frozen_string_literal: true

# Run from a candidate checkout with bundle exec ruby -Itest PATH.
# Check the actual result key with only an edit to an existing target.
require "test_helper"

class SplitKeys < Minitest::Test
  def test_content_edit
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      application = File.join(root, "config/application.rb")
      loads = Dir.glob("app/services/overrides/**/*_override.rb", base: root).sort.map do |path|
        %Q(      load Rails.root.join("#{path}"))
      end
      refute_empty loads
      Probe.write(root, "config/application.rb", File.read(application).sub(/^ +Dir.glob.*$/) { loads.join("\n") })
      path = "app/models/installer.rb"
      target = "tmp/generated/special_count.rb"
      facts = Shop.facts
      statements = {
        literal: 'require_relative "../../tmp/generated/special_count.rb"',
        joined: 'require_relative "../../tmp/generated/" + %w[special count].join("_") + ".rb"',
        interpolated: 'require_relative "../../tmp/generated/#{%w[special count].join("_")}.rb"'
      }
      missed = statements.filter_map do |name, stmt|
        Probe.write(root, path, "class Installer; def self.run; #{stmt}; end; end")
        states = [false, true, false].map do |active|
          Probe.write(root, target, active ? 'GiftCoupon.define_singleton_method(:count) { "local" }' : "nil")
          ws = Sigfactory::Workspace.new(root)
          [ws.send(:other_texts, [path]).key?(target), ws.send(:results_key, facts, [path])]
        end
        assert_equal states.first, states.last
        p [name, states.map(&:first), states.map { _1.last[0, 10] }]
        name if states[0].last == states[1].last
      end
      assert_empty missed
    end
  end
end
