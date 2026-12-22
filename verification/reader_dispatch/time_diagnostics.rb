# frozen_string_literal: true

require "test_helper"
require "open3"
require "json"

class TimeDiagnostics < Minitest::Test
  def test_zone
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.unlink(File.join(dir, Sigfactory::Workspace::FACTS))
      Probe.write(dir, "app/models/zone_reader.rb", <<~SRC)
        class ZoneReader
          def label = Time.zone.name
          def list = Time.zone.to_a
          def typo = Time.zone.nmae
          def independent = "hi".upcaes
        end
      SRC
      observations = %i[plain prepend restore].map do |stage|
        change = stage == :prepend ? "Time.singleton_class.prepend(OddZone)" : "nil"
        Probe.write(dir, "app/models/zone_change.rb", <<~SRC)
          class ZoneChange
            module OddZone
              def zone = nil
            end
            def run = #{change}
          end
        SRC
        check_runtime(dir, stage)
        code, msg, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, code, msg + err
        slot = File.readlines(File.join(dir, "sig/sigfactory/time.rbs")).grep(/self\.zone:/).map(&:strip)
        code, msg, err = Shop.sigfactory(dir, "check", "--json", "--no-baseline")
        assert_equal 1, code, msg + err
        diagnostics = msg.lines.grep(/zone_reader\.rb/).map do |line|
          JSON.parse(line).values_at("line", "id")
        end.sort
        p [stage, slot, diagnostics]
        [slot, diagnostics]
      end
      baseline = ENV["TIME_BASELINE"] == "1"
      type = baseline ? "::ActiveSupport::TimeZone" : "untyped"
      lines = baseline ? [3, 4, 5] : [5]
      expected = [["def self.zone: () -> #{type}"], lines.map { |n| [n, "Ruby::NoMethod"] }]
      assert_equal [expected] * 3, observations
    end
  end

  private

  def check_runtime(dir, stage)
    out, err, status = Bundler.with_unbundled_env do
      Open3.capture3(RbConfig.ruby, "-e", <<~SRC, chdir: dir)
        require_relative "config/environment"
        Rails.application.eager_load!
        ZoneChange.new.run
        results = %i[label list typo independent].map do |name|
          ZoneReader.new.public_send(name).class
        rescue NoMethodError => e
          [e.class, e.name]
        end
        p results
      SRC
    end
    assert status.success?, err
    pair = stage == :prepend ? [[NoMethodError, :name], Array] : [String, [NoMethodError, :to_a]]
    expected = pair + [[NoMethodError, :nmae], [NoMethodError, :upcaes]]
    assert_equal expected.inspect, out.lines.last.strip
  end
end
