# frozen_string_literal: true

# Run with sibling.rb beside this file. Only the directory spelling changes.
require_relative "sibling"

class CheckedSiblingTest
  def test_literal_rake
    rake_load('load Rails.root.join("tmp/generated/special_count.rake")')
  end

  def test_split_rake
    rake_load('Dir[Rails.root.join("tmp", "generated", "*.rake")].each { |path| load path }')
  end

  def test_recursive_rake
    rake_load('Dir[Rails.root.join("**", "special_*.rake")].each { |path| load path }')
  end

  def rake_load(statement)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "tmp/generated/special_count.rake", 'GiftCoupon.define_singleton_method(:count) { "local" }')
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            #{statement}
          end
        end
      SRC
      check_installer(root)
    end
  end
end
