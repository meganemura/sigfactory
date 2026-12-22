# frozen_string_literal: true

# Run from a candidate checkout with SIGFACTORY_CHECKER=scarp bundle
# exec ruby -Itest /path/to/replay.rb. Set REPLAY_EDITS=1 to edit and restore the
# loaded caller without deleting facts between generations.
require "test_helper"
require "open3"
require "rbs"

class LoadedCallers < Minitest::Test
  {
    ruby: "vendor/crating/caller.rb",
    other_suffix: "vendor/crating/caller.rules",
    versioned: "vendor/crating/ruby/3.4.0/caller.rb"
  }.each do |label, path|
    define_method("test_#{label}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
        Probe.write(root, "app/models/crate.rb", <<~SRC)
          class Crate
            def initialize
              @size = 1
            end

            def size = @size
          end
        SRC
        Probe.write(root, "app/models/crating.rb", <<~SRC)
          class Crating
            def self.build(on, name) = on.public_send(name)
            def self.fresh = build(Crate, :new)
          end
        SRC
        Probe.write(root, "config/initializers/crating.rb", "Rails.application.config.to_prepare { load Rails.root.join(#{path.dump}) }\n")
        edits = ENV["REPLAY_EDITS"] == "1" ? [false, true, false] : [true]
        snapshots = edits.map do |changed|
          call = changed ? "Crating.build(Crate, %w[al locate].join)" : "Crating.fresh"
          Probe.write(root, path, "CRATED = #{call}\n")
          script = 'require_relative "config/environment"; Rails.application.eager_load!; p [Crating.fresh.size, CRATED.size]'
          out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
          assert ok.success?, err
          assert_equal changed ? "[1, nil]" : "[1, 1]", out.lines.last.strip
          code, msg, err = Shop.sigfactory(root, "rbs")
          assert_equal 0, code, msg + err
          text = File.read(File.join(root, "sig/sigfactory/crate.rbs"))
          members = RBS::Parser.parse_signature(text).last.flat_map(&:members)
          ivars = members.grep(RBS::AST::Members::InstanceVariable).select { _1.name == :@size }
          readers = members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == :size }
          types = ivars.map { _1.type.to_s } + readers.flat_map(&:overloads).map { _1.method_type.type.return_type.to_s }
          assert_equal 1, ivars.size
          assert_equal 1, readers.size
          assert_equal 1, readers.first.overloads.size
          p [path, changed, types]
          [text, types]
        end
        assert_equal snapshots.first, snapshots.last if edits.size > 1
        assert_empty snapshots.fetch(edits.index(true)).last - ["::Integer | nil", "::Integer?", "nil | ::Integer", "untyped"]
      end
    end
  end
end
