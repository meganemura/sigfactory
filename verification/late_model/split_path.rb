# frozen_string_literal: true

require_relative "sibling"

class CheckedSiblingTest
  def test_split_stem
    split('require_relative "../../tmp/generated/" + %w[special count].join("_") + ".rb"')
  end

  def test_split_interpolated
    split('require_relative "../../tmp/generated/#{%w[special count].join("_")}.rb"')
  end

  def test_split_control
    split('require_relative "../../tmp/generated/special_count.rb"')
  end

  def split(statement)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      # Keep all of Shop's overrides in the same order, but give every
      # load a literal path so an unrelated glob cannot mask this case.
      file = File.join(root, "config/application.rb")
      loads = Dir.glob("app/services/overrides/**/*_override.rb", base: root).sort.map do |path|
        %Q(      load Rails.root.join("#{path}"))
      end
      refute_empty loads
      Probe.write(root, "config/application.rb", File.read(file).sub(/^ +Dir.glob.*$/) { loads.join("\n") })
      Probe.write(root, "tmp/generated/special_count.rb", 'GiftCoupon.define_singleton_method(:count) { "local" }')
      Probe.write(root, "app/models/installer.rb", "class Installer; def self.run; #{statement}; end; end")
      check_installer(root)
    end
  end
end
