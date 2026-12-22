# frozen_string_literal: true

# From the candidate checkout, run bundle exec ruby -Itest /path/to/replay.rb
# Set READER_MANIFEST_DIR to a fresh directory for per-case RBS hashes.
# Each case runs in a different booted Shop and checks restoration by identity.
require "digest"
require "json"
require "test_helper"
require "open3"
require "rbs"

class TemporaryWriter < Minitest::Test
  NORMAL = %w[Shop::Application ActiveSupport::TimeZone ActiveSupport::TimeWithZone].freeze
  READERS = [["Rails", :application], ["Time", :zone], ["Time", :current]].freeze

  def read_type(root, owner, name)
    path = File.join(root, "#{owner.downcase}.rbs")
    declarations = RBS::Parser.parse_signature(File.read(path)).last
    matching = declarations.select { |decl| decl.name.to_s.delete_prefix("::") == owner }
    assert_equal 1, matching.size, owner
    methods = matching.first.members.grep(RBS::AST::Members::MethodDefinition)
    found = methods.select { |method| method.name == name && method.kind == :singleton }
    assert_equal 1, found.size, name.to_s
    assert_equal 1, found.first.overloads.size
    found.first.overloads.first.method_type.type.return_type.to_s
  end

  def record(root, kind)
    return unless (dest = ENV["READER_MANIFEST_DIR"])

    paths = Dir.glob("**/*.rbs", base: root).sort
    hashes = paths.to_h { |path| [path, Digest::SHA256.file(File.join(root, path)).hexdigest] }
    File.open(File.join(dest, "#{kind}.json"), "wx") { |file| file.puts JSON.generate(hashes) }
  end

  {
    from_date: 'Date.today.to_time.class.method(:public_send).call(%w[wi th].join, zone_default: nil) { values }',
    from_app: <<~'SOURCE',
      framework = Rails.application.class.superclass.module_parent
      framework.method(:public_send).call(%w[wi th].join, application: 7) { values }
    SOURCE
    time: 'Time.method(:public_send).call(%w[wi th].join, zone_default: nil) { values }',
    setter: <<~'SOURCE',
      old = Rails.application
      setter = Rails.method(:public_send)
      name = %w[app lication=].join
      begin
        setter.call(name, 7)
        values
      ensure
        setter.call(name, old)
      end
    SOURCE
    control: "values",
    direct: 'Rails.with(application: 7) { values }',
    key: 'Rails.with(**{%w[app lication].join.to_sym => 7}) { values }',
    dispatch: 'Rails.public_send(%w[wi th].join, **{%w[app lication].join.to_sym => 7}) { values }',
    captured: 'Rails.method(:public_send).call(%w[wi th].join, application: 7) { values }',
    both: 'Rails.method(:public_send).call(%w[wi th].join, **{%w[app lication].join.to_sym => 7}) { values }',
  }.each do |kind, call|
    define_method("test_#{kind}") do
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.unlink(File.join(dir, Sigfactory::Workspace::FACTS))
        Probe.write(dir, "app/models/temporary_read.rb", <<~SRC)
          class TemporaryRead
            def values = [Rails.application, Time.zone, Time.current]
            def run
              #{call}
            end
          end
        SRC
        script = <<~'RUBY'
          require_relative "config/environment"
          Rails.application.eager_load!
          obj = TemporaryRead.new
          app, zone, time = obj.values
          raise unless app.instance_of?(Shop::Application) && zone && time.is_a?(ActiveSupport::TimeWithZone)
          inside = obj.run
          raise unless Rails.application.equal?(app) && Time.zone.equal?(zone)
          puts inside.map { |value| value.class.name }.join(",")
        RUBY
        out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir) }
        assert status.success?, err
        expected = NORMAL.dup
        case kind
        when :control then nil
        when :time, :from_date then expected[1..] = %w[NilClass Time]
        else expected[0] = "Integer"
        end
        assert_equal expected, out.lines.last.strip.split(",")
        code, msg, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, code, msg + err
        root = File.join(dir, "sig/sigfactory")
        types = READERS.map { |owner, name| read_type(root, owner, name) }
        record(root, kind)
        p [kind, expected, types]
        hidden = %i[from_date from_app time setter key dispatch captured both].include?(kind)
        puts "Outside the library premise (#{kind})" if hidden
        types.zip(expected, NORMAL).each do |type, observed, normal|
          next if type == "untyped"

          assert_equal normal, observed, "#{kind} retained #{type} for #{observed}" unless hidden && observed != normal
          assert_equal "::#{normal}", type
        end
      end
    end
  end
end
