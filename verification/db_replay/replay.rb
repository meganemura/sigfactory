# frozen_string_literal: true

# Run from the checkout under test with bundle exec ruby -Itest /path/to/replay.rb.
require "test_helper"
require "open3"

class DbReplay < Minitest::Test
  def check_file(path, source, line, exception, name, invoke = "")
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.check_db = true\n", mode: "a")
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), source)
      program = "require_relative 'config/environment'; require_relative '#{path}'; #{invoke}"
      _, err, status = Bundler.with_unbundled_env do
        Open3.capture3(RbConfig.ruby, "-e", program, chdir: root)
      end
      refute status.success?
      assert_includes err, "#{path}:#{line}:"
      assert_match(/#{name}.*#{exception}|#{exception}.*#{name}/, err)
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      [line + 1, line].each do |n|
        assert report.lines.any? { _1.start_with?("#{path}:#{n}:") }, report + log
      end
    end
  end

  def test_skipped_add
    skipped("add_column :orders, :tracker, :string if false")
  end

  def test_accessor_does_not_run_the_block
    skipped("gate = Struct.new(:up).new(false); gate.up { add_column :orders, :tracker, :string }")
  end

  def skipped(statement)
    check_file("db/migrate/20990101000000_check_tracker.rb", <<~CODE, 4, NoMethodError, "tracker", "CheckTracker.new.up")
      class CheckTracker < ActiveRecord::Migration[8.1]
        def up
          #{statement}
          Order.new.tracker
          Order.new.trackr
        end
      end
    CODE
  end

  def test_root_removed
    seeds("Object.send(:remove_const, :RSpec)", "RSpec")
  end

  def test_nested_removed
    seeds("RSpec.send(:remove_const, :Mocks)", "Mocks")
  end

  def seeds(removal, name)
    check_file("db/seeds.rb", <<~CODE, 3, NameError, name)
      require "rspec/mocks"
      #{removal}
      RSpec::Mocks.space
      RSpec::Moks.space
    CODE
  end

  def test_lexical
    check_file("db/seeds.rb", <<~CODE, 4, NameError, "Mocks")
      require "rspec/mocks"
      module LocalSeed
        module RSpec; end
        RSpec::Mocks.space
        RSpec::Moks.space
      end
    CODE
  end

  def test_shadowed
    check_file("db/seeds.rb", <<~CODE, 3, NameError, "RSpec")
      def self.require(feature) = false
      require "rspec/mocks"
      RSpec::Mocks.space
      RSpec::Moks.space
    CODE
  end

  def test_private
    check_file("db/seeds.rb", <<~CODE, 3, NameError, "Mocks")
      require "rspec/mocks"
      RSpec.private_constant :Mocks
      RSpec::Mocks.space
      RSpec::Moks.space
    CODE
  end
end
