# frozen_string_literal: true

require "test_helper"

class EnvironmentReaderTest < Minitest::Test
  def test_environment_preserves_dynamic_and_inherited_predicates
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "sig/sigfactory")
      probe = "app/models/environment_probe.rb"
      Probe.write(dir, probe, <<~SRC)
        class EnvironmentProbe
          def test_env = Rails.env.test?
          def preview
            env = Rails.env
            env.preview? && !env.empty?
          end
        end
      SRC
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.readlines(File.join(path, "rails.rbs"), chomp: true).grep(/^  def self.env:/)
      end
      typed = ["  def self.env: () -> ::ActiveSupport::EnvironmentInquirer"]
      assert_equal typed, read.call
      inquirer = File.join(path, "active_support/environment_inquirer.rbs")
      assert_includes File.read(inquirer), "def preview?:"
      refute_includes File.read(inquirer), "def empty?:"
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", probe)
      assert_equal 0, status, out + err
      Probe.write(dir, probe, "class EnvironmentProbe\n  def current = Rails.env.staging?\nend\n")
      assert_equal typed, read.call
      assert_includes File.read(inquirer), "def staging?:"
      refute_includes File.read(inquirer), "def preview?:"
      Probe.write(dir, "app/models/environment_write.rb", <<~SRC)
        class EnvironmentWrite
          def change = Rails.instance_variable_set(:@_env, 7)
        end
      SRC
      unknown = ["  def self.env: () ?{ (untyped) -> untyped } -> untyped"]
      assert_equal unknown, read.call
      patch = "Rails.env.define_singleton_method(:empty?) { 7 }"
      Probe.write(dir, "app/models/environment_write.rb", "class EnvironmentWrite\n  def change = #{patch}\nend\n")
      assert_equal unknown, read.call
      Probe.write(dir, "app/models/environment_write.rb", "class EnvironmentWrite; end\n")
      Probe.write(dir, "config/initializers/env_patch.rb", patch)
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      assert_equal unknown, read.call
    end
  end
end
