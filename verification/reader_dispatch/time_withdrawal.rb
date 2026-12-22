# frozen_string_literal: true

require "test_helper"
require "open3"
require "rbs"
require "digest"

class TimeWithdrawal < Minitest::Test
  INDIRECT = 'Date.today.to_time.class.method(:public_send).call(%w[wi th].join, zone_default: nil) { values }'
  APP_READS = %i[zone_value now_value zone_again now_again].freeze

  def test_withdrawal
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.unlink(File.join(dir, Sigfactory::Workspace::FACTS))
      File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") do |file|
        file.puts "\nSigfactory.types_from_bodies = true"
      end
      trees = {}
      retained = {}
      scenarios = { plain: "values", visible: "Time.with(zone_default: nil) { values }", indirect: INDIRECT }
      unless ENV["TIME_PREPEND"] == "0"
        scenarios[:prepend] = "(Time.singleton_class.prepend(OddZone); values)"
      end
      scenarios[:restore] = "values"
      scenarios.each do |key, expression|
        Probe.write(dir, "app/models/clock_reader.rb", <<~SRC)
          #{key == :prepend ? "module OddZone; def zone = nil; end" : ""}
          class ClockReader
            def zone_value = Time.zone
            def now_value = Time.current
            def zone_again = zone_value
            def now_again = now_value
            def values = [zone_value, now_value, zone_again, now_again]
            def run = #{expression}
          end
        SRC
        check_runtime(dir, key)
        status, msg, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, msg + err
        root = File.join(dir, "sig/sigfactory")
        trees[key] = Dir.glob("**/*.rbs", base: root).to_h do |path|
          [path, Digest::SHA256.file(File.join(root, path)).hexdigest]
        end
        types = reads(root, "time", :singleton, %i[zone current])
        types.merge!(reads(root, "clock_reader", :instance, APP_READS))
        p [key, types]
        if key == :indirect
          puts "Outside the library premise (computed dispatch and indirect receiver)"
          next
        end
        if %i[plain restore].include?(key)
          expected = %w[::ActiveSupport::TimeZone ::ActiveSupport::TimeWithZone]
          assert_equal expected * 3, types.values
          next
        end
        claims = types.reject { |_, type| type == "untyped" }
        retained[key] = claims unless claims.empty?
      end
      before, after = trees.values_at(:plain, :restore)
      assert_empty (before.keys | after.keys).reject { |path| before[path] == after[path] }
      assert_empty retained
    end
  end

  private

  def check_runtime(dir, key)
    script = <<~RUBY
      require_relative "config/environment"
      Rails.application.eager_load!
      zone = Time.zone
      raise unless zone.is_a?(ActiveSupport::TimeZone)
      p ClockReader.new.run.map { |v| v.class.name }
      raise unless #{key == :prepend ? "Time.zone.nil?" : "Time.zone.equal?(zone)"}
    RUBY
    out, err, status = Bundler.with_unbundled_env do
      Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir)
    end
    assert status.success?, err
    expected = %i[visible indirect prepend].include?(key) ? %w[NilClass Time] : %w[ActiveSupport::TimeZone ActiveSupport::TimeWithZone]
    assert_equal (expected * 2).inspect, out.lines.last.strip
  end

  def reads(root, file, kind, names)
    decls = RBS::Parser.parse_signature(File.read(File.join(root, "#{file}.rbs"))).last
    methods = decls.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    names.to_h do |name|
      matches = methods.select { |m| m.name == name && m.kind == kind }
      assert_equal 1, matches.size, name.to_s
      assert_equal 1, matches.first.overloads.size, name.to_s
      [name, matches.first.overloads.first.method_type.type.return_type.to_s]
    end
  end
end
