# frozen_string_literal: true

# Run from the candidate checkout with its own Shop and gem.
# SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest /path/to/replay.rb
# Set FACTORY_DEFAULT=1 for the default configuration and FACTORY_SUPER=1
# to add super() in every constructor. The fixtures never call allocate.
require "test_helper"
require "open3"
require "json"
require "rbs"

class InheritedInitReplay < Minitest::Test
  MODELS = { "Stamp" => "Time", "Ledger" => "Hash", "Dated" => "Date", "PlainBox" => "Object" }.freeze

  def test_factory_results
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.unlink(File.join(dir, Sigfactory::Workspace::FACTS))
      unless ENV["FACTORY_DEFAULT"] == "1"
        File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") do |file|
          file.puts "\nSigfactory.types_from_bodies = true"
        end
      end
      MODELS.each do |name, parent|
        Probe.write(dir, "app/models/#{basename(name)}.rb", <<~SRC)
          class #{name} < #{parent}
            def initialize
              #{"super()" if ENV["FACTORY_SUPER"] == "1"}
              @mark = 1
            end
            attr_reader :mark
          end
        SRC
      end
      Probe.write(dir, "app/models/observed.rb", <<~SRC)
        class Observed
          def self.values
            [Stamp.new, Stamp.at(0), Ledger.new, Ledger.new.merge({}), Ledger[],
             Dated.new, Dated.today, PlainBox.new]
          end
        end
      SRC
      observe(dir)
      code, msg, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, code, msg + err
      failures = []
      MODELS.each_key do |name|
        path = File.join(dir, "sig/sigfactory/#{basename(name)}.rbs")
        declarations = RBS::Parser.parse_signature(File.read(path)).last
        owner = declarations.find { |d| d.name.to_s.delete_prefix("::") == name }
        refute_nil owner
        members = owner.members
        fields = members.grep(RBS::AST::Members::InstanceVariable).select { |m| m.name == :@mark }
        methods = members.grep(RBS::AST::Members::MethodDefinition).select { |m| m.name == :mark && m.kind == :instance }
        assert_equal 1, methods.size
        assert_equal 1, methods.first.overloads.size
        types = fields.map(&:type) + [methods.first.overloads.first.method_type.type.return_type]
        p [name, types.map(&:to_s)]
        next if name == "PlainBox"

        # The same slot must permit both observed outcomes. Surface any
        # unfamiliar presentation for review rather than treating it as safe.
        types.each do |type|
          failures << [name, type.to_s] unless ["untyped", "::Integer | nil", "nil | ::Integer"].include?(type.to_s)
        end
      end
      assert_empty failures
    end
  end

  private

  def basename(name) = name == "PlainBox" ? "plain_box" : name.downcase

  def observe(dir)
    script = <<~'RUBY'
      require_relative "config/environment"
      Rails.application.eager_load!
      seen = {}.compare_by_identity
      trace = TracePoint.new(:call) do |event|
        seen[event.self] = true if event.method_id == :initialize && [Stamp, Ledger, Dated, PlainBox].include?(event.defined_class)
      end
      values = trace.enable { Observed.values }
      puts JSON.generate(values.map { |v| [v.class.name, v.mark, seen.key?(v)] })
    RUBY
    out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir) }
    assert status.success?, err
    # merge copies an initialized value without calling initialize on the copy.
    expected = [["Stamp", 1, true], ["Stamp", nil, false], ["Ledger", 1, true],
                ["Ledger", 1, false], ["Ledger", nil, false], ["Dated", 1, true],
                ["Dated", nil, false], ["PlainBox", 1, true]]
    assert_equal expected, JSON.parse(out.lines.last)
  end
end
