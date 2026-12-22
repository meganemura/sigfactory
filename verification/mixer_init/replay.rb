# frozen_string_literal: true

# Run from the candidate checkout with its own Shop fixture.
# SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest /absolute/path/to/replay.rb
# Set MIXER_DEFAULT=1 to leave types_from_bodies at its default.
# Set MIXER_READER=1 to check the public attr_reader as well as its ivar.
require "test_helper"
require "open3"

class MixerInitReplay < Minitest::Test
  def test_reversed_mixer
    observations = {}
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      clear_cache(dir)
      unless ENV["MIXER_DEFAULT"] == "1"
        File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") do |file|
          file.puts "\nSigfactory.types_from_bodies = true"
        end
      end
      { control: "", via: "Crate.prepend(SkipInit)", direct: "SkipInit.install", restore: "" }.each do |key, expr|
        Probe.write(dir, "app/models/crate.rb", <<~SRC)
          class Crate
            def initialize
              @size = 1
            end
            #{ENV["MIXER_READER"] == "1" ? "attr_reader :size" : "def size = @size"}
          end
          module SkipInit
            def initialize
            end
            def self.install
              prepend_features(Crate)
            end
          end
          #{expr}
        SRC
        script = <<~RUBY
          require_relative "config/environment"
          Rails.application.eager_load!
          p [Crate.instance_method(:initialize).owner, Crate.new.size]
        RUBY
        out, err, status = Bundler.with_unbundled_env do
          Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir)
        end
        assert status.success?, err
        assert_equal expr.empty? ? "[Crate, 1]" : "[SkipInit, nil]", out.lines.last.strip
        observations[key] = [:incremental, :fresh].map do |mode|
          clear_cache(dir) if mode == :fresh
          code, msg, error = Shop.sigfactory(dir, "rbs")
          assert_equal 0, code, msg + error
          lines = File.readlines(File.join(dir, "sig/sigfactory/crate.rbs")).map(&:strip)
          slots = lines.grep(/\A(?:@size:|def size:)/)
          assert slots.any? { |line| line.start_with?("def size:") }
          p [key, mode, out.lines.last.strip, slots]
          slots
        end
      end
    end
    observations.each_value { |warm, fresh| assert_equal fresh, warm }
    assert_equal observations[:control], observations[:restore]
    # A missing ivar annotation is a withdrawal. Restrict this check to
    # the spellings observed in Shop and flag unfamiliar output for review.
    [:via, :direct].each do |key|
      observations.fetch(key).first.each do |line|
        type = line.split(/: | -> /).last
        assert_includes ["untyped", "nil", "::Integer | nil", "nil | ::Integer", "::Integer?", "(::Integer | nil)"], type, key.to_s
      end
    end
  end

  def clear_cache(dir)
    [Sigfactory::Workspace::FACTS, Sigfactory::Workspace::RESULTS].each do |relative|
      path = File.join(dir, relative)
      File.unlink(path) if File.exist?(path)
    end
  end
end
