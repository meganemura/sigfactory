# frozen_string_literal: true

require "test_helper"
require_relative "boot_gate"
require "open3"
require "rbs"
require "digest"

class LateLoad < Minitest::Test
  def test_late_mixer
    mode = ENV.fetch("READER_RELOAD", "0")
    replay = mode != "0"
    path = replay ? "config/initializers/odd_change.rb" : "lib/odd_change.rb"
      path = "lib/odd_change.rules" if !replay && ENV["READER_FILES"] == "1"
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      trees = {}
      observations = {}
      %i[plain direct loaded restore].each do |stage|
        mixer = "Time.singleton_class.prepend(OddZone)"
        body = case mode
               when "0" then mixer
               when "1" then "while Thread.current[:odd_zone]; #{mixer}; break; end"
               when "return" then "return unless Thread.current[:odd_zone]; #{mixer}"
               when "array", "tap" then BootGate.source(mode, :odd_zone, mixer)
               else raise ArgumentError, mode
               end
        Probe.write(root, path, stage == :loaded ? body : "nil")
        call = stage == :direct ? mixer : "load Rails.root.join('#{path}')"
        Probe.write(root, "app/models/temporary_read.rb", <<~SRC)
          module OddZone
            def zone = 7
          end
          class TemporaryRead
            def run = #{call}
          end
        SRC
        script = <<~RUBY
          require_relative "config/environment"
          Rails.application.eager_load!
          before = Time.zone.class.name
          Thread.current[:odd_zone] = #{replay}
          TemporaryRead.new.run
          puts [before, Time.zone.class.name].join(",")
        RUBY
        out, err, status = Bundler.with_unbundled_env do
          Open3.capture3(RbConfig.ruby, "-e", script, chdir: root)
        end
        assert status.success?, err
        changed = %i[direct loaded].include?(stage)
        normal = "ActiveSupport::TimeZone"
        assert_equal [normal, changed ? "Integer" : normal], out.lines.last.strip.split(",")
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        dir = File.join(root, "sig/sigfactory")
        trees[stage] = Dir.glob("**/*.rbs", base: dir).to_h do |path|
          [path, Digest::SHA256.file(File.join(dir, path)).hexdigest]
        end
        decls = RBS::Parser.parse_signature(File.read(File.join(dir, "time.rbs"))).last
        methods = decls.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
        zone = methods.select { |m| m.name == :zone && m.kind == :singleton }
        assert_equal 1, zone.size
        assert_equal 1, zone.first.overloads.size
        observations[stage] = zone.first.overloads.first.method_type.type.return_type.to_s
        p [stage, out.lines.last.strip, observations[stage]]
      end
      assert_empty (trees[:plain].keys | trees[:restore].keys).reject { |p| trees[:plain][p] == trees[:restore][p] }
      assert_equal %w[untyped untyped], observations.values_at(:direct, :loaded)
      assert_equal ["::ActiveSupport::TimeZone"] * 2, observations.values_at(:plain, :restore)
    end
  end
end
