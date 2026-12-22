# frozen_string_literal: true

require "test_helper"

# Check generated Rails signatures before and after application writes.
class ApplicationPathsTest < Minitest::Test
  def test_path_readers_follow_the_application_and_configuration
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "sig/sigfactory/rails.rbs")
      probe = "app/models/path_probe.rb"
      Probe.write(dir, probe, "class PathProbe\n  def location = Rails.root.join('cfg')\n  def public_dir = Rails.public_path.join('static')\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.readlines(path, chomp: true).grep(/^  def self\.(root|public_path):/)
      end
      typed = ["  def self.public_path: () -> ::Pathname", "  def self.root: () -> ::Pathname"]
      assert_equal typed, read.call
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", probe)
      assert_equal 0, status, out + err
      Probe.write(dir, "app/models/path_write.rb", "class PathWrite\n  def change = Rails.application.config.root = '/tmp'\nend\n")
      assert_equal typed, read.call
      Probe.write(dir, "app/models/path_write.rb", "class PathWrite\n  def change(other) = Rails.application.config = other\nend\n")
      assert_match(/root: .* -> untyped$/, read.call.last)
      Probe.write(dir, "app/models/path_write.rb", <<~SRC)
        class PathWrite
          def switch = Rails.application.config.define_singleton_method(:root) { ["tmp", "file"] }
        end
      SRC
      assert_match(/root: .* -> untyped$/, read.call.last)
      Probe.write(dir, "app/models/path_write.rb", <<~SRC)
        class PathWrite
          def change
            Rails.application = Struct.new(:config).new(Struct.new(:root).new(7))
          end
        end
      SRC
      assert_equal ["  def self.public_path: () ?{ (untyped) -> untyped } -> untyped",
                    "  def self.root: () ?{ (untyped) -> untyped } -> untyped"], read.call
    end
  end
end
