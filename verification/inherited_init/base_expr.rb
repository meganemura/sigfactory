# frozen_string_literal: true

require "test_helper"
require "open3"
require "rbs"

class BaseExpression < Minitest::Test
  { direct: "Time", chained: "Struct.new(:value).then { Time }", local: "Struct.new(:value)" }.each do |name, parent|
    define_method("test_#{name}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.types_from_bodies = #{ENV.fetch("FACTORY_DEFAULT", "0") != "1"}" }
        Probe.write(root, "app/models/stamp.rb", <<~SRC)
          class Stamp < #{parent}
            def initialize
              @mark = 1
            end
            attr_reader :mark
            def self.sample = #{name == :local ? "new" : "at(0)"}
          end
        SRC
        script = 'require_relative "config/environment"; Rails.application.eager_load!; p [Stamp.new.mark, Stamp.sample.mark]'
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        assert_equal name == :local ? "[1, 1]" : "[1, nil]", out.lines.last.strip
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        text = File.read(File.join(root, "sig/sigfactory/stamp.rbs"))
        members = RBS::Parser.parse_signature(text).last.flat_map(&:members)
        fields = members.grep(RBS::AST::Members::InstanceVariable).select { _1.name == :@mark }
        readers = members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == :mark }
        assert_equal 1, readers.size
        assert_equal 1, readers.first.overloads.size
        types = fields.map { _1.type.to_s } + [readers.first.overloads.first.method_type.type.return_type.to_s]
        p [name, out.lines.last.strip, types]
        accepted = ["untyped", "::Integer | nil", "nil | ::Integer"]
        accepted << "::Integer" if name == :local
        assert_empty types - accepted
      end
    end
  end
end
