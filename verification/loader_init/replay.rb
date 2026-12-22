# frozen_string_literal: true

# From a candidate checkout run SIGFACTORY_CHECKER=scarp bundle exec ruby
# -Itest /absolute/path/to/replay.rb. LOADER_DEFAULT=1 leaves body inference off.
require "test_helper"
require "open3"

class LoaderInitReplay < Minitest::Test
  ARGS = '("lo" + "ad", Crate, %w[al locate].join.to_sym)'
  CASES = {
    control: "Loader.load(Crate, :new)",
    literal: "Loader.load(Crate, :allocate)",
    constant: "Loader.try#{ARGS}",
    public_send: "Loader.new.class.public_send#{ARGS}",
    lookup: "Loader.new.class.try#{ARGS}",
    no_visible_call: "Loader.new.class.try#{ARGS}",
    restore: "Loader.load(Crate, :new)"
  }.freeze

  def test_loader
    failures = []
    observed = {}
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      unless ENV["LOADER_DEFAULT"] == "1"
        File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") do |file|
          file.puts "\nSigfactory.types_from_bodies = true"
        end
      end
      Probe.write(dir, "app/models/crate.rb", <<~RUBY)
        class Crate
          def initialize
            @size = 1
          end
          attr_reader :size
        end
      RUBY
      CASES.each do |key, call|
        Probe.write(dir, "app/models/loader.rb", <<~RUBY)
          class Loader
            def self.load(records, direction)
              records.public_send(direction)
            end
          end
          #{"Loader.load(Crate, :new)" unless key == :no_visible_call}
          $loaded_crate = #{call}
        RUBY
        script = <<~RUBY
          require_relative "config/environment"
          Rails.application.eager_load!
          p [$loaded_crate.class, $loaded_crate.size]
        RUBY
        out, err, status = Bundler.with_unbundled_env do
          Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir)
        end
        assert status.success?, err
        initialized = [:control, :restore].include?(key)
        assert_equal initialized ? "[Crate, 1]" : "[Crate, nil]", out.lines.last.strip
        [Sigfactory::Workspace::FACTS, Sigfactory::Workspace::RESULTS].each do |relative|
          path = File.join(dir, relative)
          File.unlink(path) if File.exist?(path)
        end
        code, msg, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, code, msg + err
        slots = File.readlines(File.join(dir, "sig/sigfactory/crate.rbs")).map(&:strip).grep(/\A(?:@size:|def size:)/)
        assert slots.any? { |line| line.start_with?("def size:") }
        observed[key] = slots
        p [key, out.lines.last.strip, slots]
        next if initialized

        # Scope the comparison to the two Shop slots and flag unknown spellings.
        slots.each do |line|
          type = line.split(/: | -> /).last
          failures << [key, line] unless ["untyped", "nil", "::Integer?", "::Integer | nil", "(::Integer | nil)"].include?(type)
        end
      end
    end
    assert_equal observed[:control], observed[:restore]
    assert_empty failures
  end
end
